import uuid
import hashlib
from decimal import Decimal
from typing import Optional, Dict, Any
from .base import PaymentProvider, PaymentLinkResult, PaymentWebhookVerificationResult

MOCK_SECRET_SALT = "smartbook_mock_payment_salt_2026"

class MockPaymentProvider(PaymentProvider):
    """
    Mock implementation of PaymentProvider.
    Designed for local unit/integration tests, offline development, and thesis defense
    without relying on external internet networks or live banking credentials.
    """

    def __init__(self, base_url: str = "https://mock-pay.smartbook.local"):
        self.base_url = base_url

    def create_payment(
        self,
        order_id: str,
        amount: Decimal,
        description: str,
        return_url: Optional[str] = None,
        order_code: Optional[int] = None
    ) -> PaymentLinkResult:
        short_order = order_id.replace("-", "")[:8].upper()
        unique_suffix = uuid.uuid4().hex[:6].upper()
        tx_code = f"MOCK-TX-{short_order}-{unique_suffix}"
        idemp_key = f"IDEMP-{uuid.uuid4().hex}"

        # Generate deterministic mock signature for tamper protection testing
        amt_str = f"{Decimal(str(amount)):.2f}"
        sig_data = f"{tx_code}:{order_id}:{amt_str}:{MOCK_SECRET_SALT}"
        mock_signature = hashlib.sha256(sig_data.encode("utf-8")).hexdigest()

        payment_url = (
            f"{self.base_url}/checkout?"
            f"tx={tx_code}&order_id={order_id}&amount={amt_str}&sig={mock_signature}"
        )
        mock_qr = f"00020101021238540010A000000727012400069704220110MOCK{short_order}5303704540{int(amount)}5802VN62150811{tx_code}6304"

        return PaymentLinkResult(
            payment_url=payment_url,
            transaction_code=tx_code,
            idempotency_key=idemp_key,
            amount=amount,
            currency="VND",
            qr_code=mock_qr,
            order_code=order_code,
            extra_data={"signature": mock_signature, "description": description}
        )

    def verify_webhook(
        self,
        payload: Dict[str, Any],
        headers: Optional[Dict[str, Any]] = None
    ) -> PaymentWebhookVerificationResult:
        tx_code = payload.get("transaction_code")
        order_id = payload.get("order_id")
        raw_status = payload.get("status", "SUCCESS").upper()
        raw_amount = payload.get("amount")
        signature = payload.get("signature")

        if not tx_code or not order_id or raw_amount is None:
            return PaymentWebhookVerificationResult(
                is_valid=False,
                transaction_code=tx_code or "",
                order_id=order_id or "",
                amount=Decimal("0.00"),
                status="FAILED",
                error_message="Thiếu thông tin bắt buộc trong webhook payload (transaction_code, order_id, amount)."
            )

        amount = Decimal(str(raw_amount))
        amt_str = f"{amount:.2f}"

        # Check signature if provided
        if signature:
            expected_sig = hashlib.sha256(
                f"{tx_code}:{order_id}:{amt_str}:{MOCK_SECRET_SALT}".encode("utf-8")
            ).hexdigest()
            if signature != expected_sig:
                return PaymentWebhookVerificationResult(
                    is_valid=False,
                    transaction_code=tx_code,
                    order_id=order_id,
                    amount=amount,
                    status="FAILED",
                    error_message="Chữ ký Webhook không hợp lệ (Signature mismatch).",
                    raw_data=payload
                )

        normalized_status = "SUCCESS" if raw_status in ("SUCCESS", "PAID", "00") else "FAILED"
        if raw_status in ("CANCELLED", "CANCELED"):
            normalized_status = "CANCELLED"

        return PaymentWebhookVerificationResult(
            is_valid=True,
            transaction_code=tx_code,
            order_id=order_id,
            amount=amount,
            status=normalized_status,
            raw_data=payload
        )
