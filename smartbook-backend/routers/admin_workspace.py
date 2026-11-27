from datetime import datetime, timedelta, timezone
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import distinct, func, or_
from sqlalchemy.orm import Session

import models
import schemas
import security
from database import get_db

router = APIRouter(prefix="/admin", tags=["Admin Panel"],
                   dependencies=[Depends(security.get_current_admin_user)])
VIETNAM = timezone(timedelta(hours=7))


class BookInput(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    title: str = Field(min_length=1, max_length=300)
    author: str = Field(min_length=1, max_length=300)
    categories: str | None = Field(default=None, max_length=300)
    description: str | None = Field(default=None, max_length=20000)
    price: Decimal = Field(default=0, ge=0, max_digits=10, decimal_places=2)
    is_free: bool = True


class AccountState(BaseModel):
    model_config = ConfigDict(extra="forbid")
    is_active: bool


@router.get("/overview")
def overview(db: Session = Depends(get_db)):
    return {
        "books": db.query(models.Book).count(),
        "readable": db.query(models.Book).filter(models.Book.content_url.is_not(None),
                                                models.Book.content_url != "").count(),
        "indexed": db.query(func.count(distinct(models.BookChunk.book_id))).filter(
            models.BookChunk.embedding.is_not(None)).scalar(),
        "users": db.query(models.User).count(),
        "active_users": db.query(models.User).filter(models.User.is_active.is_(True)).count(),
        "readers": db.query(func.count(distinct(models.Library.user_id))).filter(
            models.Library.reading_progress > 0).scalar(),
        "recent_books": [
            schemas.BookResponse.model_validate(book)
            for book in db.query(models.Book).order_by(models.Book.created_at.desc(), models.Book.id)
            .limit(5).all()
        ],
    }


@router.get("/books")
def list_books(
    q: str = Query("", max_length=250),
    page: int = Query(1, ge=1),
    size: int = Query(15, ge=1, le=60),
    mode: str = Query("", pattern="^(|free|paid|missing)$"),
    db: Session = Depends(get_db),
):
    query = db.query(models.Book)
    if q.strip():
        pattern = f"%{q.strip()}%"
        query = query.filter(or_(models.Book.title.ilike(pattern), models.Book.author.ilike(pattern),
                                 models.Book.id.ilike(pattern)))
    if mode == "free":
        query = query.filter(models.Book.is_free.is_(True))
    if mode == "paid":
        query = query.filter(models.Book.is_free.is_(False))
    if mode == "missing":
        query = query.filter(or_(models.Book.content_url.is_(None), models.Book.content_url == ""))
    items = query.order_by(models.Book.title, models.Book.id).offset((page - 1) * size).limit(size).all()
    indexed = {row[0] for row in db.query(models.BookChunk.book_id).filter(
        models.BookChunk.book_id.in_([book.id for book in items]),
        models.BookChunk.embedding.is_not(None),
    ).distinct()}
    return {"total": query.count(), "items": [
        {**schemas.BookResponse.model_validate(book).model_dump(mode="json"), "indexed": book.id in indexed}
        for book in items
    ]}


@router.post("/books", status_code=201, response_model=schemas.BookResponse)
def create_book(request: BookInput, db: Session = Depends(get_db)):
    values = request.model_dump()
    if not request.is_free and request.price <= 0:
        raise HTTPException(422, "Sách bản quyền cần có giá lớn hơn 0.")
    if request.is_free:
        values["price"] = 0
    book = models.Book(**values)
    db.add(book)
    db.commit()
    db.refresh(book)
    return book


@router.put("/books/{book_id}", response_model=schemas.BookResponse)
def update_book(book_id: str, request: BookInput, db: Session = Depends(get_db)):
    book = db.get(models.Book, book_id)
    if not book:
        raise HTTPException(404, "Không tìm thấy sách.")
    if not request.is_free and request.price <= 0:
        raise HTTPException(422, "Sách bản quyền cần có giá lớn hơn 0.")
    for key, value in request.model_dump().items():
        setattr(book, key, 0 if key == "price" and request.is_free else value)
    db.commit()
    db.refresh(book)
    return book


@router.get("/users")
def list_users(
    q: str = Query("", max_length=250),
    page: int = Query(1, ge=1),
    size: int = Query(15, ge=1, le=60),
    db: Session = Depends(get_db),
):
    query = db.query(models.User, models.UserProfile.display_name).outerjoin(
        models.UserProfile, models.UserProfile.user_id == models.User.id)
    if q.strip():
        pattern = f"%{q.strip()}%"
        query = query.filter(or_(models.User.email.ilike(pattern), models.UserProfile.display_name.ilike(pattern)))
    rows = query.order_by(models.User.email, models.User.id).offset((page - 1) * size).limit(size).all()
    return {"total": query.count(), "items": [
        {**schemas.UserResponse.model_validate(user).model_dump(), "display_name": name}
        for user, name in rows
    ]}


@router.patch("/users/{user_id}/status", response_model=schemas.UserResponse)
def set_account_status(user_id: str, request: AccountState, db: Session = Depends(get_db)):
    user = db.get(models.User, user_id)
    if not user:
        raise HTTPException(404, "Không tìm thấy người dùng.")
    if (user.role or "").lower() == "admin":
        raise HTTPException(403, "Không thể khóa hoặc mở khóa tài khoản quản trị tại đây.")
    user.is_active = request.is_active
    db.commit()
    db.refresh(user)
    return user


@router.get("/reports")
def reports(days: int = Query(30, ge=7, le=90), db: Session = Depends(get_db)):
    today = datetime.now(VIETNAM).date()
    start_date = today - timedelta(days=days - 1)
    start = datetime.combine(start_date, datetime.min.time(), VIETNAM)
    day = func.date(func.timezone("Asia/Bangkok", models.Order.created_at))
    orders = db.query(day, models.Order.status, func.count(models.Order.id), func.sum(models.Order.amount)).filter(
        models.Order.created_at >= start
    ).group_by(day, models.Order.status).all()
    timeline = {(start_date + timedelta(days=i)).isoformat(): {"orders": 0, "completed": 0, "amount": 0} for i in range(days)}
    status_counts = {}
    for order_date, status, count, amount in orders:
        bucket = timeline.get(order_date.isoformat())
        if bucket is None:
            continue
        bucket["orders"] += count
        status_counts[status] = status_counts.get(status, 0) + count
        if status == "COMPLETED":
            bucket["completed"] += count
            bucket["amount"] += int(amount or 0)
    readers = func.count(distinct(models.Library.user_id))
    top_read = db.query(models.Book.title, readers).join(
        models.Library, models.Library.book_id == models.Book.id
    ).filter(models.Library.reading_progress > 0).group_by(models.Book.id, models.Book.title).order_by(
        readers.desc(), models.Book.title
    ).limit(8).all()
    return {
        "timeline": [{"date": key, **value} for key, value in timeline.items()],
        "statuses": status_counts,
        "top_read": [{"title": title, "readers": count} for title, count in top_read],
    }
