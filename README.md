# SmartBook

SmartBook là dự án demo đọc sách thông minh. Độc giả có thể tìm sách, theo dõi tiến độ và dùng AI trong lúc đọc. Quản trị viên quản lý kho sách, tài khoản và báo cáo qua giao diện web.

## Cấu trúc dự án

| Thư mục | Nội dung |
| --- | --- |
| [smartbook-backend](smartbook-backend) | API FastAPI, xác thực JWT, PostgreSQL với pgvector, tích hợp Gemini và các luồng thanh toán |
| [smartbook_mobile](smartbook_mobile) | Ứng dụng Flutter cho người đọc trên thiết bị di động và web. Giao diện quản trị nằm trong [admin_web](smartbook_mobile/admin_web) |

## Chức năng

- **Độc giả** tìm và lọc sách, đọc thử hoặc mở sách đã mua, lưu tiến độ, đánh dấu đoạn văn và chỉnh sửa hồ sơ.
- **Đọc offline** trên Android và iOS. SQLite lưu nội dung sách miễn phí đã tải và tiến độ theo tài khoản trên thiết bị.
- **Trợ lý AI** dịch, giải thích và tóm tắt đoạn được chọn. Hỏi đáp theo sách có thể truy xuất các đoạn đã lập chỉ mục để làm ngữ cảnh.
- **Quản trị** nhập sách từ Google Books hoặc nhập thủ công, đồng bộ nội dung từ Project Gutenberg, quản lý sách và người dùng, lập chỉ mục AI, xem báo cáo và xuất CSV.

## Mô tả hệ thống

SmartBook kết hợp kho sách, trình đọc và công cụ quản trị trong một hệ thống dùng chung dữ liệu. Độc giả có thể đọc tác phẩm miễn phí, xem thử hoặc mở tác phẩm đã mua. Trình đọc hiển thị sách HTML, hỗ trợ mục lục, tìm trong nội dung, tùy chỉnh hiển thị và lưu vị trí đọc. Khi gặp đoạn khó, người đọc có thể bôi đen để dịch, tóm tắt hoặc giải thích, hoặc mở hội thoại về cả tác phẩm.

Quản trị viên theo dõi danh mục, tình trạng nội dung và chỉ mục AI của từng ấn phẩm. Dashboard tổng hợp dữ liệu kho sách và hoạt động đọc. Trang báo cáo tổng hợp đơn hàng theo kỳ và hỗ trợ xuất CSV.

## Kiến trúc

```mermaid
flowchart LR
    Reader["Flutter · Ứng dụng độc giả"]
    Admin["HTML/CSS/JS · Web quản trị"]
    API["FastAPI · REST API và xác thực JWT"]
    DB[("PostgreSQL / Supabase · pgvector")]
    Local[("SQLite · Android và iOS")]
    Redis[("Redis · tùy cấu hình")]
    Sources["Google Books và Project Gutenberg"]
    AI["Gemini · Sinh phản hồi"]
    Reader --> API
    Admin --> API
    Reader <--> Local
    API --> DB
    API --> Redis
    API --> Sources
    API --> AI
```

- **Ứng dụng Flutter** tổ chức mã theo lớp giao diện, mô hình nghiệp vụ và truy cập dữ liệu. ViewModel quản lý trạng thái, repository kết nối với nguồn dữ liệu, Dio gửi HTTP tới API.
- **Backend FastAPI** chia router theo xác thực, người dùng, sách, tủ sách, AI, thanh toán và quản trị. Pydantic định nghĩa dữ liệu vào/ra. SQLAlchemy ánh xạ mô hình sang PostgreSQL. JWT xác thực phiên và backend kiểm tra vai trò ở các API quản trị.
- **Web quản trị** là giao diện HTML, CSS và JavaScript được FastAPI phục vụ tại `/admin-panel/`. Cả web quản trị và ứng dụng độc giả đều thao tác qua API trên cùng cơ sở dữ liệu.
- **Dữ liệu thiết bị** dùng SQLite cho sách tải và tiến độ offline trên Android/iOS. PostgreSQL lưu dữ liệu dùng chung bao gồm tài khoản, danh mục, tủ sách, đơn hàng và chỉ mục AI.

### Mô hình dữ liệu chính

| Nhóm | Bảng | Vai trò |
| --- | --- | --- |
| Người dùng | `users`, `user_profiles` | Tài khoản, vai trò và thông tin hồ sơ |
| Danh mục và tủ sách | `books`, `library`, `highlights` | Thông tin sách, tiến độ, trạng thái đọc, đánh dấu và trích dẫn |
| AI | `book_chunks`, `chat_messages`, `user_recommendations` | Đoạn văn và vector, lịch sử hội thoại, kết quả gợi ý |
| Thanh toán | `orders`, `payment_transactions`, `user_purchases` | Trạng thái đơn, giao dịch và quyền đọc đã mua |

## Phương pháp thực hiện

### Nhập và phát hành nội dung sách

1. Quản trị viên tìm và nhập thông tin thư mục từ **Google Books** hoặc tạo bản ghi thủ công.
2. Với tác phẩm có nguồn phù hợp, quản trị viên đồng bộ HTML từ **Project Gutenberg**. Công cụ đọc dùng HTML để hiển thị nội dung, mục lục và liên kết trong sách.
3. Khi độc giả mở sách, backend kiểm tra quyền đọc dựa trên loại ấn phẩm và thông tin đã mua. Ứng dụng lưu tiến độ vào tủ sách để khôi phục lần đọc sau.

### Hỏi đáp theo sách bằng RAG

1. Khi lập chỉ mục, backend chuyển HTML thành văn bản rồi chia thành các đoạn tối đa 1.000 ký tự với phần chồng lấn 200 ký tự.
2. Mô hình embedding `BAAI/bge-base-en-v1.5` tạo vector 768 chiều cho từng đoạn. PostgreSQL lưu văn bản và vector qua extension **pgvector**.
3. Với câu hỏi cụ thể, backend tạo vector cho câu hỏi, tìm các đoạn gần nhất theo khoảng cách cosine trong cuốn sách, rồi gửi câu hỏi kèm ngữ cảnh cho **Gemini**.
4. Với yêu cầu tóm tắt toàn tác phẩm, hệ thống có thể trả phần giới thiệu đã lưu nếu sách có dữ liệu phù hợp. Các công cụ dịch, giải thích và tóm tắt đoạn văn gửi trực tiếp phần người đọc bôi đen.

### Lưu và đồng bộ khi đọc offline

1. Trên Android hoặc iOS, độc giả mở một sách miễn phí khi có mạng và chọn **Lưu để đọc offline**. Ứng dụng ghi HTML và tiến độ vào SQLite theo cặp tài khoản và mã sách.
2. Khi mất mạng, mở lại sách đã tải từ **Tủ sách → Sách đọc offline**. Tiến độ mới được lưu trên máy và đánh dấu đang chờ đồng bộ.
3. Khi gọi lại được API, ứng dụng gửi tiến độ đang chờ. Mỗi cập nhật có số phiên bản riêng để một phản hồi cũ không xóa nhầm trạng thái chờ của tiến độ mới hơn.

## Công nghệ và công cụ

| Phần | Công nghệ, thư viện hoặc công cụ |
| --- | --- |
| Ứng dụng độc giả | Dart, Flutter, Provider, Dio, Flutter Secure Storage, flutter_widget_from_html |
| Web quản trị | HTML, CSS, JavaScript, Fetch API |
| Backend | Python, FastAPI, Uvicorn, Pydantic, SQLAlchemy, JWT |
| Cơ sở dữ liệu | PostgreSQL trên Supabase, pgvector, SQLite qua sqflite, Redis tùy cấu hình |
| Xử lý nội dung và AI | Beautiful Soup, LangChain, Hugging Face embeddings, Gemini |
| Tích hợp | Google Books, Project Gutenberg, PayOS và cổng thanh toán mô phỏng |
| Phát triển và kiểm thử | Git/GitHub, Docker Compose, DBeaver, Swagger UI, Chrome và Playwright |

## Chạy trên Windows

Chuẩn bị Python, Flutter SDK, Chrome và một cơ sở dữ liệu PostgreSQL có bật extension `vector`. Bạn có thể dùng Supabase hoặc PostgreSQL cục bộ. Nếu dùng Docker, [docker-compose.yml](smartbook-backend/docker-compose.yml) có cấu hình PostgreSQL và Redis cho môi trường phát triển.

### Terminal 1 · Backend

Tạo `smartbook-backend/.env` với cấu hình của bạn. Các giá trị bên dưới chỉ là tên biến.

```dotenv
DATABASE_URL=
SECRET_KEY=
GOOGLE_API_KEY=
GEMINI_API_KEY=
REDIS_URL=
```

`DATABASE_URL` và `SECRET_KEY` dùng cho kết nối cơ sở dữ liệu và xác thực. Điền `GOOGLE_API_KEY` để tìm qua Google Books và `GEMINI_API_KEY` để dùng AI. Thêm `REDIS_URL` nếu chạy Redis. Trên cơ sở dữ liệu mới, chạy `CREATE EXTENSION IF NOT EXISTS vector;` trước khi khởi động backend. Dùng tài khoản có vai trò quản trị để đăng nhập web admin.

```powershell
cd smartbook-backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000
```

- Swagger UI tại [127.0.0.1:8000/docs](http://127.0.0.1:8000/docs).
- Web quản trị tại [127.0.0.1:8000/admin-panel/](http://127.0.0.1:8000/admin-panel/). FastAPI phục vụ giao diện này cùng API.

### Terminal 2 · Ứng dụng người đọc

```powershell
cd smartbook_mobile
flutter pub get
flutter run -d chrome --web-port 8080
```

Mở [127.0.0.1:8080](http://127.0.0.1:8080). Để chạy Android Emulator, xem ID qua `flutter devices` rồi dùng `flutter run -d <device-id>`. Bản web gọi API ở `127.0.0.1:8000`; Android Emulator dùng `10.0.2.2:8000`.

## Kiểm thử và phạm vi bản demo

Kiểm thử trên Chrome với backend thật đã đi qua các luồng đăng nhập, tìm và mở sách, tìm trong nội dung, mở tủ sách và chỉnh sửa hồ sơ. Phần quản trị đã được kiểm tra với dashboard, danh sách sách và người dùng, tìm sách trên Google Books và xuất báo cáo CSV. Các thao tác ghi như mua sách, xóa sách và khóa tài khoản cần cơ sở dữ liệu thử nghiệm. Đọc offline cần kiểm thử trên thiết bị Android hoặc iOS.

Các vấn đề đã ghi nhận trong đợt kiểm thử gồm bản ghi trùng trong tủ sách và một lần API gợi ý sách vượt thời gian chờ.

## Đóng góp

- Chạy `flutter analyze` trong `smartbook_mobile` để kiểm tra mã Flutter.
- Dùng cơ sở dữ liệu thử nghiệm cho các thao tác thay đổi sách, tài khoản hoặc đơn hàng.
- Giữ `.env`, khóa ký ứng dụng và tài liệu cá nhân bên ngoài commit.
