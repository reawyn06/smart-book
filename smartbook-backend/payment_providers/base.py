from abc import ABC, abstractmethod
from dataclasses import dataclass
from decimal import Decimal
from typing import Optional, Dict, Any

@dataclass
class PaymentLinkResult:
    payment_url: str
    transaction_code: str
    idempotency_key: str
    amount: Decimal
    currency: str = "VND"
    qr_code: Optional[str] = None
    order_code: Optional[int] = None
    extra_data: Optional[Dict[str, Any]] = None

@dataclass
class PaymentWebhookVerificationResult:
    is_valid: bool
    transaction_code: str
    order_id: str
    amount: Decimal
    status: str  # "SUCCESS", "FAILED", "CANCELLED"
    order_code: Optional[int] = None
    error_message: Optional[str] = None
    raw_data: Optional[Dict[str, Any]] = None

class PaymentProvider(ABC):
    """
    Abstract Base Class for Payment Gateway Providers.
    Decouples core business logic from specific payment providers (Mock, PayOS, VNPay, etc.)
    """

    @abstractmethod
    def create_payment(
        self,
        order_id: str,
        amount: Decimal,
        description: str,
        return_url: Optional[str] = None,
        order_code: Optional[int] = None
    ) -> PaymentLinkResult:
        """Create a payment session/link for the order"""
        pass

    @abstractmethod
    def verify_webhook(
        self,
        payload: Dict[str, Any],
        headers: Optional[Dict[str, Any]] = None
    ) -> PaymentWebhookVerificationResult:
        """Verify the integrity and validity of the incoming payment webhook/callback"""
        pass
