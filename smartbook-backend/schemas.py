from pydantic import BaseModel, ConfigDict, EmailStr, Field, HttpUrl, StringConstraints, field_validator
from typing import Annotated, Literal, Optional, Dict, Any
from datetime import datetime
from decimal import Decimal

class UserCreate(BaseModel):
    email: str
    password: str

class UserResponse(BaseModel):
    id: str
    email: str
    role: str
    is_active: bool

    class Config:
        from_attributes = True

class ProfileUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    display_name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)] | None = None
    bio: Annotated[str, StringConstraints(strip_whitespace=True, max_length=240)] | None = None
    avatar_url: HttpUrl | None = None

    @field_validator("avatar_url")
    @classmethod
    def validate_avatar_url(cls, value):
        if value and (value.scheme != "https" or value.username or value.password or len(str(value)) > 2048):
            raise ValueError("Đường dẫn ảnh phải dùng HTTPS và không chứa thông tin đăng nhập.")
        return value


class UserProfileResponse(UserResponse):
    display_name: str | None = None
    bio: str | None = None
    avatar_url: str | None = None


class Token(BaseModel):
    access_token: str
    token_type: str

class TokenData(BaseModel):
    email: str | None = None

class BookCreate(BaseModel):
    id: str
    title: str
    author: str
    description: str | None = None
    cover_url: str | None = None
    content_url: str | None = None

class BookResponse(BaseModel):
    id: str
    title: str
    author: str
    categories: str | None = "Chưa phân loại"
    description: str | None
    cover_url: str | None
    content_url: str | None
    price: Decimal
    is_free: bool

    class Config:
        from_attributes = True

class GoogleBookResult(BaseModel):
    id: str
    title: str
    author: str
    categories: str | None = "Chưa phân loại"
    description: str | None = None
    cover_url: str | None = None

class ChatRequest(BaseModel):
    question: str

class ChatResponse(BaseModel):
    answer: str
    context_used: int

class LibraryItemResponse(BaseModel):
    id: int
    user_id: str
    book_id: str
    status: str
    reading_progress: float
    is_favorite: bool
    book: BookResponse


class LibraryAddRequest(BaseModel):
    book_id: str
    status: str = "Reading"

class HighlightRequest(BaseModel):
    book_id: str
    selected_text: str
    note: str = None

class ProgressUpdate(BaseModel):
    progress: float

class QuickActionRequest(BaseModel):
    action: Literal["translate", "summarize", "explain"]
    text: str

class FavoriteAuthorRequest(BaseModel):
    author_name: str

class OrderCreateRequest(BaseModel):
    book_id: str
    payment_method: str = Field(default="PAYOS")

class OrderResponse(BaseModel):
    id: str
    user_id: str
    book_id: str
    amount: Decimal
    currency: str
    status: str
    order_code: Optional[int] = None
    payment_url: Optional[str] = None
    created_at: datetime
    class Config: from_attributes = True

class OrderStatusResponse(BaseModel):
    order_id: str
    book_id: str
    status: str
    amount: Decimal
    currency: str
    has_purchased: bool
    transaction_status: Optional[str] = None

class PaymentWebhookRequest(BaseModel):
    data: Optional[Dict[str, Any]] = None
    transaction_code: Optional[str] = None
    order_id: Optional[str] = None
    status: Optional[str] = None
    amount: Optional[Decimal] = None
    signature: Optional[str] = None

class PaymentTransactionResponse(BaseModel):
    id: str
    order_id: str
    payment_method: str
    amount: Decimal
    currency: str
    status: str
    transaction_code: Optional[str] = None
    created_at: datetime
    class Config: from_attributes = True

class UserPurchaseResponse(BaseModel):
    id: str
    user_id: str
    book_id: str
    order_id: Optional[str] = None
    purchased_at: datetime
    class Config: from_attributes = True