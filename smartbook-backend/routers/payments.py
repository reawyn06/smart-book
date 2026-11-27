import json
import hashlib
import time
from decimal import Decimal
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from typing import List
import models
import schemas
import security
from database import get_db
from payment_providers import get_payment_provider
from payment_providers.mock_provider import MOCK_SECRET_SALT

router = APIRouter(
    prefix="/payments",
    tags=["Payments"]
)

def execute_payment_entitlement(
    db: Session,
    order: models.Order,
    transaction: models.PaymentTransaction,
    status_to_set: str,
    raw_data: dict | None = None
) -> dict:
    """
    Hàm xử lý cập nhật trạng thái thanh toán, bảo đảm Idempotency và cấp quyền đọc sách.
    Tự động liên kết:
    Order -> COMPLETED
    PaymentTransaction -> SUCCESS
    UserPurchase -> Ghi nhận quyền sở hữu độc nhất
    Library -> Tự động bổ sung vào tủ sách cá nhân
    """
    raw_str = json.dumps(raw_data, default=str) if raw_data else None

    # 1. Idempotency Check: Nếu giao dịch đã hoàn tất trước đó, không ghi đè, không sinh duplicate
    if transaction.status == "SUCCESS":
        return {
            "message": "Giao dịch đã được ghi nhận thành công trước đó (Idempotent OK).",
            "order_id": order.id,
            "status": "COMPLETED"
        }

    if status_to_set == "SUCCESS":
        transaction.status = "SUCCESS"
        transaction.raw_callback_data = raw_str
        order.status = "COMPLETED"

        # 2. Cấp quyền sở hữu sách (Entitlement)
        existing_purchase = db.query(models.UserPurchase).filter(
            models.UserPurchase.user_id == order.user_id,
            models.UserPurchase.book_id == order.book_id
        ).first()

        if not existing_purchase:
            purchase = models.UserPurchase(
                user_id=order.user_id,
                book_id=order.book_id,
                order_id=order.id,
                payment_id=transaction.id
            )
            db.add(purchase)

        # 3. Tự động thêm vào Tủ sách cá nhân (Library) nếu chưa có
        existing_library = db.query(models.Library).filter(
            models.Library.user_id == order.user_id,
            models.Library.book_id == order.book_id
        ).first()

        if not existing_library:
            library_entry = models.Library(
                user_id=order.user_id,
                book_id=order.book_id,
                reading_progress=0.0
            )
            db.add(library_entry)

        db.commit()
        db.refresh(order)
        db.refresh(transaction)

        return {
            "message": "Xác nhận thanh toán thành công, đã cấp quyền sở hữu và thêm sách vào tủ sách.",
            "order_id": order.id,
            "status": "COMPLETED"
        }
    else:
        transaction.status = status_to_set
        transaction.raw_callback_data = raw_str
        if status_to_set == "CANCELLED":
            order.status = "CANCELLED"
        db.commit()
        db.refresh(order)
        db.refresh(transaction)

        return {
            "message": f"Giao dịch cập nhật trạng thái {status_to_set}.",
            "order_id": order.id,
            "status": order.status
        }


@router.post("/orders", response_model=schemas.OrderResponse, status_code=status.HTTP_201_CREATED)
def create_order(
    request: schemas.OrderCreateRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """
    Tạo đơn hàng mua sách và khởi tạo phiên thanh toán với PaymentProvider.
    Bảo đảm 8 Core Business Invariants:
    - Không mua sách miễn phí
    - Không mua lại sách đã sở hữu
    - Tái sử dụng đơn PENDING nếu có
    """
    # 1. Kiểm tra sách tồn tại
    book = db.query(models.Book).filter(models.Book.id == request.book_id).first()
    if not book:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy cuốn sách này trong hệ thống."
        )

    # 2. Kiểm tra sách có phải sách miễn phí không
    if book.is_free or book.price <= 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cuốn sách này miễn phí. Bạn có thể mở đọc ngay mà không cần tạo đơn mua."
        )

    # 3. Kiểm tra người dùng đã sở hữu sách này chưa
    existing_purchase = db.query(models.UserPurchase).filter(
        models.UserPurchase.user_id == current_user.id,
        models.UserPurchase.book_id == book.id
    ).first()
    if existing_purchase:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Bạn đã sở hữu bản quyền cuốn sách này rồi."
        )

    # 4. Kiểm tra xem người dùng đã có Order PENDING nào trước đó cho cuốn sách này chưa
    pending_order = db.query(models.Order).filter(
        models.Order.user_id == current_user.id,
        models.Order.book_id == book.id,
        models.Order.status == "PENDING"
    ).order_by(models.Order.created_at.desc()).first()

    if pending_order:
        # Nếu đã có Order PENDING và có payment_url, tái sử dụng để tránh trùng rác
        if pending_order.payment_url:
            return pending_order
        order = pending_order
    else:
        # 5. Khởi tạo đơn hàng mới
        int_order_code = int(time.time() * 1000) % 9007199254740991
        order = models.Order(
            user_id=current_user.id,
            book_id=book.id,
            amount=book.price,
            currency="VND",
            status="PENDING",
            order_code=int_order_code
        )
        db.add(order)
        db.flush()

    if not order.order_code:
        order.order_code = int(time.time() * 1000) % 9007199254740991

    # 6. Gọi PaymentProvider để sinh phiên thanh toán
    try:
        provider = get_payment_provider(request.payment_method)
    except (ValueError, NotImplementedError) as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e)
        )

    pay_result = provider.create_payment(
        order_id=order.id,
        amount=order.amount,
        description=f"Thanh toan {order.order_code}"[:25],
        order_code=order.order_code
    )

    # 7. Lưu bản ghi PaymentTransaction
    tx = models.PaymentTransaction(
        order_id=order.id,
        payment_method=request.payment_method.upper().strip(),
        amount=order.amount,
        currency=order.currency,
        status="PENDING",
        transaction_code=pay_result.transaction_code,
        idempotency_key=pay_result.idempotency_key,
        payment_url=pay_result.payment_url,
        qr_code=pay_result.qr_code
    )
    db.add(tx)
    db.commit()
    db.refresh(order)

    return order


@router.post("/webhook")
def payment_webhook(
    request: schemas.PaymentWebhookRequest,
    db: Session = Depends(get_db)
):
    """
    Webhook tiếp nhận kết quả thanh toán từ Cổng thanh toán (PayOS, VNPay, Mock).
    Bảo đảm:
    - Hỗ trợ cả PayOS chuẩn Open Banking và Mock Webhook
    - Xác minh chữ ký số chống giả mạo
    - Đối soát số tiền giao dịch
    - Idempotency tuyệt đối
    - Ghi nhận quyền sở hữu (UserPurchase) và đưa vào Library
    """
    tx = None
    order = None

    # 1. Nhận diện nếu payload từ PayOS (chứa object 'data' và 'orderCode')
    if request.data and isinstance(request.data, dict) and "orderCode" in request.data:
        order_code = request.data.get("orderCode")
        order = db.query(models.Order).filter(models.Order.order_code == order_code).first()
        if order:
            tx = order.latest_transaction

    # 2. Hoặc tìm qua transaction_code chuẩn
    if not tx and request.transaction_code:
        tx = db.query(models.PaymentTransaction).filter(
            models.PaymentTransaction.transaction_code == request.transaction_code
        ).first()
        if tx:
            order = db.query(models.Order).filter(models.Order.id == tx.order_id).first()

    if not tx or not order:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy thông tin đơn hàng hoặc giao dịch thanh toán trong hệ thống."
        )

    # 3. Xác minh qua Provider tương ứng
    provider = get_payment_provider(tx.payment_method)
    verify_result = provider.verify_webhook(request.model_dump(mode="json"))

    if not verify_result.is_valid:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=verify_result.error_message or "Xác thực Webhook không thành công."
        )

    # 4. Đối soát số tiền
    if verify_result.amount != tx.amount:
        tx.status = "FAILED"
        tx.raw_callback_data = json.dumps(request.model_dump(mode="json"), default=str)
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Số tiền không khớp. Kỳ vọng: {tx.amount}, Thực tế: {verify_result.amount}"
        )

    # 5. Cấp quyền sở hữu và chuyển đổi trạng thái an toàn
    result = execute_payment_entitlement(
        db=db,
        order=order,
        transaction=tx,
        status_to_set=verify_result.status,
        raw_data=request.model_dump(mode="json")
    )

    return result


@router.post("/mock-checkout/{order_id}")
def mock_checkout_simulation(
    order_id: str,
    action: str = "SUCCESS",  # SUCCESS, FAILED, CANCELLED
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """
    (DEMO / TEST ONLY) Giả lập người dùng thanh toán trên màn hình Mock Payment Simulator.
    Tự sinh chữ ký hợp lệ và chuyển tiếp vào luồng Webhook.
    """
    order = db.query(models.Order).filter(models.Order.id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Không tìm thấy đơn hàng.")

    if order.user_id != current_user.id and current_user.role != "admin":
        raise HTTPException(status_code=403, detail="Không có quyền truy cập đơn hàng này.")

    latest_tx = order.latest_transaction
    if not latest_tx:
        raise HTTPException(status_code=400, detail="Đơn hàng chưa có phiên giao dịch nào.")

    if latest_tx.payment_method != "MOCK":
        raise HTTPException(status_code=400, detail="Chỉ hỗ trợ mock-checkout cho phương thức MOCK.")

    tx_code = latest_tx.transaction_code
    amt_str = f"{Decimal(str(order.amount)):.2f}"
    sig_data = f"{tx_code}:{order.id}:{amt_str}:{MOCK_SECRET_SALT}"
    valid_sig = hashlib.sha256(sig_data.encode("utf-8")).hexdigest()

    webhook_payload = schemas.PaymentWebhookRequest(
        transaction_code=tx_code,
        order_id=order.id,
        status=action.upper(),
        amount=order.amount,
        signature=valid_sig
    )

    return payment_webhook(request=webhook_payload, db=db)


@router.get("/orders/{order_id}/status", response_model=schemas.OrderStatusResponse)
def get_order_status(
    order_id: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """(MOBILE CLIENT) Polling trạng thái đơn hàng và kiểm tra quyền sở hữu sách"""
    order = db.query(models.Order).filter(models.Order.id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Không tìm thấy đơn hàng.")

    if order.user_id != current_user.id and current_user.role != "admin":
        raise HTTPException(status_code=403, detail="Không có quyền truy cập đơn hàng này.")

    has_purchased = db.query(models.UserPurchase).filter(
        models.UserPurchase.user_id == order.user_id,
        models.UserPurchase.book_id == order.book_id
    ).first() is not None

    latest_tx = order.latest_transaction
    tx_status = latest_tx.status if latest_tx else None

    return schemas.OrderStatusResponse(
        order_id=order.id,
        book_id=order.book_id,
        status=order.status,
        amount=order.amount,
        currency=order.currency,
        has_purchased=has_purchased,
        transaction_status=tx_status
    )


@router.get("/orders/{order_id}", response_model=schemas.OrderResponse)
def get_order_detail(
    order_id: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """Lấy chi tiết đơn hàng (Chỉ chủ đơn hàng hoặc Admin mới có quyền xem)"""
    order = db.query(models.Order).filter(models.Order.id == order_id).first()
    if not order:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy đơn hàng."
        )

    if order.user_id != current_user.id and current_user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bạn không có quyền truy cập đơn hàng này."
        )

    return order


@router.post("/orders/{order_id}/cancel", response_model=schemas.OrderResponse)
def cancel_order(
    order_id: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """
    (MOBILE CLIENT) Hủy đơn hàng đang chờ thanh toán (PENDING -> CANCELLED).
    Cho phép người dùng hoặc ứng dụng Mobile chủ động hủy đơn khi:
    - Người dùng bấm nút 'Hủy thanh toán' trên màn hình Checkout
    - Hết thời hạn thanh toán (Timeout)
    - Người dùng đổi ý muốn chọn tác phẩm khác
    """
    order = db.query(models.Order).filter(models.Order.id == order_id).first()
    if not order:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy đơn hàng."
        )

    if order.user_id != current_user.id and current_user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bạn không có quyền hủy đơn hàng này."
        )

    if order.status == "COMPLETED":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Đơn hàng đã được thanh toán thành công, không thể hủy."
        )

    if order.status == "CANCELLED":
        return order

    order.status = "CANCELLED"

    # Đồng thời cập nhật trạng thái các PaymentTransaction đang PENDING sang CANCELLED
    pending_txs = db.query(models.PaymentTransaction).filter(
        models.PaymentTransaction.order_id == order.id,
        models.PaymentTransaction.status == "PENDING"
    ).all()
    for tx in pending_txs:
        tx.status = "CANCELLED"

    db.commit()
    db.refresh(order)
    return order



@router.get("/orders/{order_id}/transactions", response_model=List[schemas.PaymentTransactionResponse])
def get_order_transactions(
    order_id: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """Lấy danh sách các giao dịch thanh toán thuộc một đơn hàng"""
    order = db.query(models.Order).filter(models.Order.id == order_id).first()
    if not order:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy đơn hàng."
        )

    if order.user_id != current_user.id and current_user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bạn không có quyền truy cập thông tin giao dịch này."
        )

    transactions = db.query(models.PaymentTransaction).filter(
        models.PaymentTransaction.order_id == order_id
    ).order_by(models.PaymentTransaction.created_at.desc()).all()

    return transactions


@router.get("/my-purchases", response_model=List[schemas.UserPurchaseResponse])
@router.get("/bought-books", response_model=List[schemas.UserPurchaseResponse])
def get_my_purchases(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(security.get_current_user)
):
    """Lấy danh sách các cuốn sách người dùng hiện tại đã mua bản quyền (Hỗ trợ cả /my-purchases và /bought-books)"""
    purchases = db.query(models.UserPurchase).filter(
        models.UserPurchase.user_id == current_user.id
    ).order_by(models.UserPurchase.purchased_at.desc()).all()

    return purchases

