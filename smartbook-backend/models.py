import uuid
from database import Base
from pgvector.sqlalchemy import Vector
from sqlalchemy.orm import relationship
from datetime import datetime
from sqlalchemy import Column, Integer, String, ForeignKey, DateTime, Text, Boolean, Float, Numeric, func, BigInteger
def generate_uuid():
    return str(uuid.uuid4())

class User(Base):
    __tablename__ = "users"

    id = Column(String, primary_key=True, default=generate_uuid, index=True)
    email = Column(String, unique=True, index=True, nullable=False)
    password_hash = Column(String, nullable=False)
    role = Column(String, default="User")
    is_active = Column(Boolean, default=True)


class UserProfile(Base):
    __tablename__ = "user_profiles"

    user_id = Column(String, ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    display_name = Column(String(60), nullable=True)
    bio = Column(String(240), nullable=True)
    avatar_url = Column(String(2048), nullable=True)


class Book(Base):
    __tablename__ = "books"
    id = Column(String, primary_key=True, default=generate_uuid)
    title = Column(String, nullable=False)
    author = Column(String, nullable=False)
    categories = Column(String, nullable=True)
    description = Column(Text, nullable=True)
    cover_url = Column(Text, nullable=True)
    content_url = Column(Text, nullable=True)
    price = Column(Numeric(10, 2), default=0.0)
    is_free = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    orders = relationship("Order", backref="book")
    purchases = relationship("UserPurchase", backref="book")

class BookChunk(Base):
    __tablename__ = "book_chunks"

    id = Column(Integer, primary_key=True, index=True)
    book_id = Column(String, ForeignKey("books.id", ondelete="CASCADE"))
    chunk_index = Column(Integer)
    content_text = Column(String)
    embedding = Column(Vector(768))
    book = relationship("Book")

class ChatMessage(Base):
    __tablename__ = "chat_messages"

    id = Column(Integer, primary_key=True, index=True)
    book_id = Column(String, ForeignKey("books.id", ondelete="CASCADE"))
    user_id = Column(String, ForeignKey("users.id"))
    role = Column(String)
    content = Column(String)

class Library(Base):
    __tablename__ = "library"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, ForeignKey("users.id", ondelete="CASCADE"))
    book_id = Column(String, ForeignKey("books.id", ondelete="CASCADE"))
    status = Column(String, default="Reading")
    reading_progress = Column(Float, default=0.0)
    is_favorite = Column(Boolean, default=False)

class Highlight(Base):
    __tablename__ = "highlights"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, ForeignKey("users.id", ondelete="CASCADE"))
    book_id = Column(String, ForeignKey("books.id", ondelete="CASCADE"))
    selected_text = Column(String)
    note = Column(String, nullable=True)

class UserRecommendation(Base):
    __tablename__ = "user_recommendations"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, ForeignKey("users.id"))
    book_id = Column(String, ForeignKey("books.id"))
    reason = Column(Text)
    created_at = Column(DateTime, default=datetime.utcnow)

class FavoriteAuthor(Base):
    __tablename__ = "favorite_authors"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, ForeignKey("users.id", ondelete="CASCADE"))
    author_name = Column(String, index=True)

class Order(Base):
    __tablename__ = "orders"
    id = Column(String, primary_key=True, default=generate_uuid)
    user_id = Column(String, ForeignKey("users.id"), nullable=False)
    book_id = Column(String, ForeignKey("books.id"), nullable=False)
    amount = Column(Numeric(10, 2), nullable=False)
    currency = Column(String, default="VND")
    status = Column(String, default="PENDING")
    order_code = Column(BigInteger, unique=True, nullable=True)
    payment_url = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    transactions = relationship("PaymentTransaction", back_populates="order")

    @property
    def latest_transaction(self):
        if self.transactions:
            return sorted(self.transactions, key=lambda x: x.created_at, reverse=True)[0]
        return None

class PaymentTransaction(Base):
    __tablename__ = "payment_transactions"
    id = Column(String, primary_key=True, default=generate_uuid)
    order_id = Column(String, ForeignKey("orders.id"), nullable=False)
    payment_method = Column(String, nullable=False)
    amount = Column(Numeric(10, 2), nullable=False)
    currency = Column(String, default="VND")
    status = Column(String, default="PENDING")
    transaction_code = Column(String, nullable=True)
    idempotency_key = Column(String, nullable=True)
    payment_url = Column(Text, nullable=True)
    qr_code = Column(Text, nullable=True)
    raw_callback_data = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    order = relationship("Order", back_populates="transactions")

class UserPurchase(Base):
    __tablename__ = "user_purchases"
    id = Column(String, primary_key=True, default=generate_uuid)
    user_id = Column(String, ForeignKey("users.id"), nullable=False)
    book_id = Column(String, ForeignKey("books.id"), nullable=False)
    order_id = Column(String, ForeignKey("orders.id"), nullable=True)
    payment_id = Column(String, ForeignKey("payment_transactions.id"), nullable=True)
    purchased_at = Column(DateTime(timezone=True), server_default=func.now())