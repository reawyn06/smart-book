import json
import re
from functools import lru_cache
from hashlib import sha256
from pathlib import Path
from tempfile import NamedTemporaryFile, gettempdir
from time import monotonic, time
from urllib.parse import urlsplit
from typing import List
import httpx
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from langchain_google_genai import ChatGoogleGenerativeAI
from langchain_huggingface import HuggingFaceEmbeddings
from rich import status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from ai_utils import extract_json
from database import get_db
import models
import schemas
import security

router = APIRouter(
    prefix="/books",
    tags=["Books"]
)


def gutenberg_mirror(url: str) -> str | None:
    source = urlsplit(url)
    if source.hostname not in {"gutenberg.org", "www.gutenberg.org"}:
        return None
    if not re.fullmatch(r"/cache/epub/\d+/pg\d+(?:-images\.html|\.cover\.(?:small|medium)\.jpg)", source.path):
        return None
    return f"https://gutenberg.pglaf.org{source.path}"


# 1. API Lấy danh sách toàn bộ sách
@router.get("", response_model=List[schemas.BookResponse])
def get_books(skip: int = 0, limit: int = 10, db: Session = Depends(get_db)):
    return db.query(models.Book).order_by(models.Book.id).offset(skip).limit(limit).all()


# 2. API Proxy lấy ảnh bìa sách (Giải quyết dứt điểm lỗi 404 và HTTP Cleartext Traffic)
@router.get("/{book_id}/cover")
async def get_book_cover(book_id: str, db: Session = Depends(get_db)):
    """Proxy lấy ảnh bìa sách từ Google Books / Gutenberg và stream về Flutter client"""
    book = db.query(models.Book).filter(models.Book.id == book_id).first()
    if not book or not book.cover_url:
        raise HTTPException(status_code=404, detail="Không tìm thấy ảnh bìa sách.")

    url = book.cover_url

    # Ép chuyển http:// sang https:// để tránh bị Google/Android chặn
    if url.startswith("http://"):
        url = url.replace("http://", "https://")

    candidates = [url]
    mirror = gutenberg_mirror(url)
    if mirror:
        candidates.append(mirror)
    if mirror and re.fullmatch(r"[A-Za-z0-9_-]{12}", book.id) and not book.id.startswith("sb_gut_"):
        candidates.append(
            f"https://books.google.com/books/content?id={book.id}&printsec=frontcover&img=1&zoom=1"
        )

    async with httpx.AsyncClient(follow_redirects=True) as client:
        for candidate in candidates:
            try:
                resp = await client.get(candidate, timeout=5.0)
            except httpx.RequestError:
                continue
            content_type = resp.headers.get("content-type", "")
            if resp.status_code == 200 and content_type.startswith("image/"):
                return Response(content=resp.content, media_type=content_type)

    raise HTTPException(status_code=404, detail="Không thể tải ảnh bìa từ nguồn lưu trữ.")


# 3. API Tìm kiếm sách
@router.get("/search", response_model=List[schemas.BookResponse])
def search_local_books(keyword: str, db: Session = Depends(get_db)):
    """(USER) Tìm kiếm sách đã có sẵn trong kho của hệ thống (Title, Author, Categories)"""
    books = db.query(models.Book).filter(
        or_(
            models.Book.title.ilike(f"%{keyword}%"),
            models.Book.author.ilike(f"%{keyword}%"),
            models.Book.categories.ilike(f"%{keyword}%")
        )
    ).all()
    return books


@router.get("/author/{author_name}", response_model=List[schemas.BookResponse])
def get_books_by_author(
        author_name: str,
        db: Session = Depends(get_db)
):
    """Lấy danh sách tất cả các sách của một tác giả cụ thể"""
    books = db.query(models.Book).filter(
        models.Book.author.ilike(f"%{author_name}%")
    ).all()

    if not books:
        raise HTTPException(status_code=404, detail="Chưa có sách nào của tác giả này trong hệ thống.")

    return books


def _catalogue_summary(book, question: str) -> str | None:
    normalized = " ".join(question.casefold().split())
    asks_summary = any(word in normalized for word in ("tóm tắt", "summarize", "summary"))
    about_whole_book = any(word in normalized for word in (
        "tác phẩm", "cuốn sách", "toàn bộ sách", "the book", "the novel"
    ))
    if not (asks_summary and about_whole_book) or not book.description:
        return None

    from bs4 import BeautifulSoup
    description = BeautifulSoup(book.description, "html.parser").get_text(" ", strip=True)
    summary = re.split(
        r"(?:📌\s*)?(?:THÔNG TIN ẤN PHẨM|THÔNG TIN SÁCH|BOOK INFORMATION|METADATA)",
        description,
        maxsplit=1,
        flags=re.IGNORECASE,
    )[0]
    summary = re.sub(
        r"^[^\w]*(?:TÓM TẮT NỘI DUNG|SUMMARY)(?:\s*\([^)]*\))?\s*:\s*",
        "",
        summary,
        flags=re.IGNORECASE,
    ).strip()
    if not summary:
        return None
    if len(summary) > 2600:
        summary = summary[:2600].rsplit(" ", 1)[0] + "…"
    return f"Tóm tắt từ phần giới thiệu ấn phẩm:\n\n{summary}"


@router.post("/{book_id}/chat")
def chat_with_book(
        book_id: str,
        request: schemas.ChatRequest,
        db: Session = Depends(get_db),
        current_user: models.User = Depends(security.get_current_user)
):
    # 1. Kiểm tra sách có tồn tại không
    book = db.query(models.Book).filter(models.Book.id == book_id).first()
    if not book:
        raise HTTPException(status_code=404, detail="Không tìm thấy sách.")

    ai_content = _catalogue_summary(book, request.question)
    context_used = 0
    if ai_content is None:
        # 2. Nhúng câu hỏi của người dùng bằng LOCAL EMBEDDING
        embeddings = HuggingFaceEmbeddings(model_name="BAAI/bge-base-en-v1.5")
        question_vector = embeddings.embed_query(request.question)

        # 3. Semantic Search: Tìm 5 đoạn văn có nội dung gần giống câu hỏi nhất
        top_chunks = db.query(models.BookChunk).filter(
            models.BookChunk.book_id == book_id
        ).order_by(
            models.BookChunk.embedding.cosine_distance(question_vector)
        ).limit(5).all()

        if not top_chunks:
            raise HTTPException(status_code=400, detail="Sách chưa có dữ liệu AI. Vui lòng chạy API process-ai trước.")

        # 4. Gom 5 đoạn văn lại thành Context
        context_text = "\n\n---\n\n".join([chunk.content_text for chunk in top_chunks])

        # 5. Lấy lịch sử trò chuyện từ Database
        chat_history = db.query(models.ChatMessage).filter(
            models.ChatMessage.book_id == book_id,
            models.ChatMessage.user_id == current_user.id
        ).order_by(models.ChatMessage.id.desc()).limit(4).all()

        chat_history.reverse()
        history_text = "\n".join([f"{msg.role}: {msg.content}" for msg in chat_history])

        # 6. Viết Prompt
        prompt = f"""Bạn là một trợ lý ảo thông minh của ứng dụng SmartBook. Dựa vào phần nội dung trích xuất từ sách dưới đây, hãy trả lời câu hỏi của người dùng một cách chính xác. 
        Nếu thông tin không có trong nội dung này, hãy từ chối khéo léo và nói "Tôi không tìm thấy thông tin này trong sách". Không được tự bịa ra kiến thức bên ngoài.

        LỊCH SỬ TRÒ CHUYỆN GẦN ĐÂY:
        {history_text}

        NỘI DUNG TRÍCH XUẤT TỪ SÁCH:
        {context_text}

        CÂU HỎI MỚI NHẤT CỦA NGƯỜI DÙNG:
        {request.question}
        """

        # 7. Gọi Gemini để đọc và trả lời
        llm = ChatGoogleGenerativeAI(
            model="gemini-3.6-flash",
            google_api_key=security.GEMINI_API_KEY
        )

        ai_response = llm.invoke(prompt)
        ai_content = ai_response.content

        if isinstance(ai_content, list):
            ai_content = "".join(
                item.get("text", "")
                for item in ai_content
                if isinstance(item, dict)
            )

        if not isinstance(ai_content, str):
            ai_content = str(ai_content)
        context_used = len(top_chunks)

    # Lưu câu hỏi của user
    user_msg = models.ChatMessage(
        book_id=book_id,
        user_id=current_user.id,
        role="user",
        content=request.question
    )

    # Lưu câu trả lời của AI
    ai_msg = models.ChatMessage(
        book_id=book_id,
        user_id=current_user.id,
        role="assistant",
        content=ai_content
    )

    db.add(user_msg)
    db.add(ai_msg)
    db.commit()

    return {
        "answer": ai_content,
        "context_used": context_used
    }


@router.get("/{book_id}/chat/history")
def get_chat_history(
        book_id: str,
        db: Session = Depends(get_db),
        current_user: models.User = Depends(security.get_current_user)
):
    book = db.query(models.Book).filter(models.Book.id == book_id).first()
    if not book:
        raise HTTPException(status_code=404, detail="Không tìm thấy sách.")

    messages = (
        db.query(models.ChatMessage)
        .filter(
            models.ChatMessage.book_id == book_id,
            models.ChatMessage.user_id == current_user.id
        )
        .order_by(models.ChatMessage.id.asc())
        .all()
    )

    return {
        "book_id": book_id,
        "messages": [
            {
                "id": msg.id,
                "role": msg.role,
                "content": msg.content
            }
            for msg in messages
        ]
    }


@router.delete("/{book_id}/chat/history")
def clear_chat_history(
        book_id: str,
        db: Session = Depends(get_db),
        current_user: models.User = Depends(security.get_current_user)
):
    (
        db.query(models.ChatMessage)
        .filter(
            models.ChatMessage.book_id == book_id,
            models.ChatMessage.user_id == current_user.id
        )
        .delete()
    )

    db.commit()

    return {"message": "Đã xóa lịch sử chat."}


@lru_cache(maxsize=16)
def _gutenberg_html(mirror: str, original: str, cache_period: int) -> str:
    # Cache only public-source HTML, never per-account progress or purchase status.
    cache_dir = Path(gettempdir()) / "smartbook-gutenberg-cache"
    cache_file = cache_dir / (sha256(original.encode()).hexdigest() + ".html")
    cached = None
    try:
        cached = cache_file.read_text(encoding="utf-8")
        if cached.strip() and time() - cache_file.stat().st_mtime < 86400:
            return cached
    except OSError:
        pass

    with httpx.Client(timeout=8.0, follow_redirects=True) as client:
        for url in (mirror, original):
            try:
                response = client.get(url)
            except httpx.RequestError:
                continue
            if response.is_success and response.headers.get("content-type", "").startswith("text/html"):
                html = response.text
                if html.strip():
                    _save_gutenberg_html(cache_file, html)
                    return html
    if cached and cached.strip():
        return cached
    raise HTTPException(502, "Nguồn sách đang không phản hồi. Vui lòng thử lại sau.")


def _save_gutenberg_html(target: Path, html: str) -> None:
    temporary = None
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=target.parent, delete=False, mode="w", encoding="utf-8") as output:
            temporary = Path(output.name)
            output.write(html)
        temporary.replace(target)
    except OSError:
        if temporary is not None:
            try:
                temporary.unlink(missing_ok=True)
            except OSError:
                pass


@router.get("/{book_id}/read")
def open_book_for_reading(
        book_id: str,
        include_content: bool = False,
        db: Session = Depends(get_db),
        current_user: models.User = Depends(security.get_current_user)
):
    book = db.query(models.Book).filter(models.Book.id == book_id).first()
    if not book:
        raise HTTPException(status_code=404, detail="Không tìm thấy sách.")

    if not book.content_url:
        raise HTTPException(status_code=400, detail="Sách này chưa được đồng bộ nội dung.")

    has_purchased = True
    if not book.is_free:
        purchase = db.query(models.UserPurchase).filter(
            models.UserPurchase.user_id == current_user.id,
            models.UserPurchase.book_id == book_id
        ).first()

        if not purchase:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Sách này yêu cầu trả phí. Bạn phải mua sách mới có thể đọc được nội dung."
            )
        has_purchased = True

    library_entry = db.query(models.Library).filter(
        models.Library.user_id == current_user.id,
        models.Library.book_id == book_id
    ).first()

    progress = library_entry.reading_progress if library_entry else 0.0

    result = {
        "book_id": book.id,
        "title": book.title,
        "content_url": book.content_url,
        "saved_progress": progress,
        "is_free": book.is_free,
        "has_purchased": has_purchased
    }


    mirror = gutenberg_mirror(book.content_url) if include_content else None
    if mirror:
        original = f"https://www.gutenberg.org{urlsplit(book.content_url).path}"
        result["content"] = _gutenberg_html(mirror, original, int(monotonic() // 900))

    return result


@router.get("/{book_id}/similar")
def get_similar_books(
        book_id: str,
        db: Session = Depends(get_db)
):
    """Đề xuất sách tương tự với cuốn đang đọc"""
    target_book = db.query(models.Book).filter(models.Book.id == book_id).first()
    if not target_book:
        raise HTTPException(status_code=404, detail="Không tìm thấy sách.")

    candidates = db.query(models.Book).filter(models.Book.id != book_id).limit(30).all()
    if not candidates:
        return {"recommendations": []}

    catalog = "\n".join([f"- ID:{b.id} | {b.title} | {b.categories}" for b in candidates])

    prompt = f"""
    Người dùng vừa đọc xong cuốn sách sau:
- Tên: 
{target_book.title}
- Thể loại: 
{target_book.categories}
- Mô tả: 
{str(target_book.description)[:200]}...

    Hãy chọn ra 3 cuốn sách TƯƠNG TỰ nhất từ kho sách dưới đây:
    {catalog}

    Trả về chuỗi JSON thuần (Array):
    [
      {{
        "book_id": "...",
        "reason": "Lý do ngắn gọn (ví dụ: 'Cùng khám phá chủ đề bi kịch cổ điển...')"
      }}
    ]
    """

    try:
        llm = ChatGoogleGenerativeAI(model="gemini-3.6-flash", google_api_key=security.GEMINI_API_KEY)
        response = llm.invoke(prompt)

        ai_text = response.content.strip()
        if ai_text.startswith("```json"): ai_text = ai_text[7:]
        if ai_text.startswith("```"): ai_text = ai_text[3:]
        if ai_text.endswith("```"): ai_text = ai_text[:-3]

        recommendations = json.loads(ai_text.strip())

        result = []
        for rec in recommendations:
            book = db.query(models.Book).filter(models.Book.id == rec["book_id"]).first()
            if book:
                result.append({
                    "book_id": book.id,
                    "title": book.title,
                    "thumbnail": book.cover_url,
                    "categories": book.categories,
                    "reason": rec["reason"]
                })

        return {"recommendations": result}
    except Exception as e:
        return {"error": "Lỗi sinh đề xuất.", "details": str(e)}


@router.get("/discover/ai")
def discover_books_by_ai(
        genre: str = Query(..., description="Chủ đề hoặc thể loại muốn khám phá (VD: fantasy, vũ trụ, trinh thám)"),
        db: Session = Depends(get_db)
):
    """Khám phá sách theo chủ đề với sự tư vấn của AI"""
    candidates = db.query(models.Book).limit(50).all()
    catalog = "\n".join([f"- ID:{b.id} | {b.title} | {b.categories}" for b in candidates])

    prompt = f"""
    Người dùng đang muốn tìm kiếm sách với chủ đề/thể loại: "{genre}".

    Hãy lọc qua danh sách sách hiện có và chọn ra 5 cuốn phù hợp nhất với yêu cầu này.

    Danh sách:
    {catalog}

    Trả về chuỗi JSON thuần (Array):
    [
      {{
        "book_id": "...",
        "reason": "Lý do cuốn sách này phù hợp với chủ đề '{genre}'..."
      }}
    ]
    """

    try:
        llm = ChatGoogleGenerativeAI(model="gemini-3.6-flash", google_api_key=security.GEMINI_API_KEY)
        response = llm.invoke(prompt)

        recommendations = extract_json(response)

        result = []
        for rec in recommendations:
            book = db.query(models.Book).filter(models.Book.id == rec["book_id"]).first()
            if book:
                result.append({
                    "book_id": book.id,
                    "title": book.title,
                    "author": book.author,
                    "thumbnail": book.cover_url,
                    "reason": rec["reason"]
                })

        return {"topic": genre, "recommendations": result}
    except Exception as e:
        return {"error": "Lỗi khám phá sách.", "details": str(e)}