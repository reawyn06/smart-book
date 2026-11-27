from typing import Optional
from .base import PaymentProvider
from .mock_provider import MockPaymentProvider
from .payos_provider import PayOSPaymentProvider

def get_payment_provider(provider_name: Optional[str] = "MOCK") -> PaymentProvider:
    """
    Factory function to retrieve the configured PaymentProvider instance.
    Supports MOCK (Local development & defense) and PAYOS (Real VietQR Open Banking).
    """
    normalized_name = (provider_name or "MOCK").upper().strip()

    if normalized_name == "MOCK":
        return MockPaymentProvider()
    elif normalized_name == "PAYOS":
        return PayOSPaymentProvider()
    else:
        raise ValueError(f"Phương thức thanh toán không được hỗ trợ: {provider_name}")
