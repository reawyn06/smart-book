import os
import time
from decimal import Decimal
from typing import Optional, Dict, Any
from payos import PayOS
from payos.types.v2.payment_requests.payment_requests import CreatePaymentLinkRequest
from .base import PaymentProvider, PaymentLinkResult, PaymentWebhookVerificationResult

class PayOSPaymentProvider(PaymentProvider):
    """
    Real Payment Provider using PayOS Open Banking & VietQR.
    Generates dynamic VietQR codes for direct bank transfers in Vietnam.
    Verifies incoming transactions using HMAC-SHA256 checksum signatures.
    """

    def __init__(
        self,
        client_id: Optional[str] = None,
        api_key: Optional[str] = None,
        checksum_key: Optional[str] = None,
        return_url: Optional[str] = None,
        cancel_url: Optional[str] = None
    ):
        self.client_id = client_id or os.getenv("PAYOS_CLIENT_ID", "")
        self.api_key = api_key or os.getenv("PAYOS_API_KEY", "")
        self.checksum_key = checksum_key or os.getenv("PAYOS_CHECKSUM_KEY", "")
        self.default_return_url = return_url or os.getenv("PAYOS_RETURN_URL", "https://smartbook.app/payment/success")
        self.default_cancel_url = cancel_url or os.getenv("PAYOS_CANCEL_URL", "https://smartbook.app/payment/cancel")

        if not self.client_id or not self.api_key or not self.checksum_key:
            # Fallback for dev/sandbox inspection if keys are not yet pasted
            self.is_configured = False
            self.payOS = None
        else:
            self.is_configured = True
            self.payOS = PayOS(
                client_id=self.client_id,
                api_key=self.api_key,
                checksum_key=self.checksum_key
            )

    def create_payment(
        self,
        order_id: str,
        amount: Decimal,
        description: str,
        return_url: Optional[str] = None,
        order_code: Optional[int] = None
    ) -> PaymentLinkResult:
        if not self.is_configured or not self.payOS:
            raise ValueError(
                "Cổng PayOS chưa được cấu hình đầy đủ API Keys trong .env. "
                "Vui lòng thiết lập PAYOS_CLIENT_ID, PAYOS_API_KEY, PAYOS_CHECKSUM_KEY từ my.payos.vn."
            )

        # PayOS orderCode must be a 64-bit integer
        int_order_code = int(order_code) if order_code else int(time.time() * 1000) % 9007199254740991
        int_amount = int(amount)
        clean_desc = (description or f"Thanh toan {order_id[:8]}")[:25].strip()

        request_body = CreatePaymentLinkRequest(
            order_code=int_order_code,
            amount=int_amount,
            description=clean_desc,
            return_url=return_url or self.default_return_url,
            cancel_url=self.default_cancel_url
        )

        response = self.payOS.payment_requests.create(request_body)

        return PaymentLinkResult(
            payment_url=response.checkout_url,
            transaction_code=str(response.order_code),
            idempotency_key=f"PAYOS-{response.order_code}",
            amount=Decimal(str(response.amount)),
            currency="VND",
            qr_code=response.qr_code,
            order_code=response.order_code,
            extra_data={
                "account_number": response.account_number,
                "account_name": response.account_name,
                "bin": response.bin,
                "payment_link_id": response.payment_link_id,
                "status": response.status
            }
        )

    def verify_webhook(
        self,
        payload: Dict[str, Any],
        headers: Optional[Dict[str, Any]] = None
    ) -> PaymentWebhookVerificationResult:
        if not self.is_configured or not self.payOS:
            return PaymentWebhookVerificationResult(
                is_valid=False,
                transaction_code=str(payload.get("data", {}).get("orderCode", "")),
                order_id="",
                amount=Decimal("0.00"),
                status="FAILED",
                error_message="Cổng PayOS chưa được cấu hình API Keys để xác thực Webhook."
            )

        try:
            clean_payload = {
                k: payload[k]
                for k in ["code", "desc", "data", "signature"]
                if k in payload and payload[k] is not None
            }
            verified_data = self.payOS.webhooks.verify(clean_payload)
            is_success = verified_data.code == "00"
            status = "SUCCESS" if is_success else "FAILED"
            order_code = verified_data.order_code

            return PaymentWebhookVerificationResult(
                is_valid=True,
                transaction_code=str(order_code),
                order_id=str(order_code),
                amount=Decimal(str(verified_data.amount)),
                status=status,
                order_code=order_code,
                raw_data=dict(verified_data.model_dump_camel_case())
            )
        except Exception as e:
            return PaymentWebhookVerificationResult(
                is_valid=False,
                transaction_code=str(payload.get("data", {}).get("orderCode", "")),
                order_id="",
                amount=Decimal("0.00"),
                status="FAILED",
                error_message=f"Xác thực chữ ký PayOS thất bại: {str(e)}"
            )
