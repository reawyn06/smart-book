"use strict";

const app = document.querySelector("#app");
const dialog = document.querySelector("#dialog");
const toast = document.querySelector("#toast");
const root = new URL("../", location.href);
const views = {
  overview: ["Dashboard", "Tổng quan kho sách và hoạt động đọc.", "dashboard"],
  import: ["Nhập sách", "Tìm trên Google Books hoặc tạo bản ghi thủ công.", "plus"],
  books: ["Quản lý sách", "Chỉnh thông tin và đồng bộ nội dung cho từng ấn phẩm.", "books"],
  reports: ["Báo cáo", "Theo dõi đơn hàng và các sách được đọc nhiều.", "chart"],
  users: ["Người dùng", "Tìm tài khoản và quản lý quyền truy cập của độc giả.", "users"],
};
const paths = {
  book: '<path d="M3 5c4-1 7 0 9 2 2-2 5-3 9-2v14c-4-1-7 0-9 2-2-2-5-3-9-2zM12 7v14"/>',
  books: '<path d="M4 4h5v16H4zM10 4h5v16h-5zM17 5l3-1 4 15-3 1z"/>',
  dashboard: '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  chart: '<path d="M3 4v16h18M8 16v-4M13 16V8m5 8V5"/>',
  users: '<circle cx="10" cy="8" r="3"/><path d="M4 20v-2a6 6 0 0112 0v2m2-15a3 3 0 010 6m1 3a5 5 0 013 5"/>',
  search: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 17v4h16v-4"/>',
};
const state = { token: sessionStorage.getItem("smartbook-admin-token"), user: null, page: 1, q: "", mode: "", days: 30, results: [], records: [], report: null };
let generation = 0;
let toastTimer;
const number = new Intl.NumberFormat("vi-VN");
const money = new Intl.NumberFormat("vi-VN", {style: "currency", currency: "VND"});
const safe = (value) => String(value ?? "").replace(/[&<>"']/g, (char) => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[char]);
const icon = (name) => '<span class="icon" aria-hidden="true"><svg viewBox="0 0 24 24">' + paths[name] + '</svg></span>';
const url = (path) => new URL(path.replace(/^\//, ""), root);
const currentView = () => Object.hasOwn(views, location.hash.slice(1)) ? location.hash.slice(1) : "overview";
const chip = (label, variant = "") => '<span class="chip ' + variant + '">' + safe(label) + '</span>';
const notice = (text, error = false) => '<p class="notice' + (error ? " error" : "") + '" role="status">' + safe(text) + '</p>';

class RequestError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

async function api(path, {method = "GET", body, timeout = 30000} = {}) {
  const headers = state.token ? {Authorization: "Bearer " + state.token} : {};
  if (body && !(body instanceof URLSearchParams)) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(body);
  }
  const response = await fetch(url(path), {method, headers, body, signal: AbortSignal.timeout(timeout)});
  const data = await response.json().catch(() => null);
  if (!response.ok) {
    const message = typeof data?.detail === "string" ? data.detail : "Yêu cầu chưa thực hiện được.";
    throw new RequestError(response.status, message);
  }
  return data;
}

function showToast(text) {
  clearTimeout(toastTimer);
  toast.textContent = text;
  toast.hidden = false;
  toastTimer = setTimeout(() => { toast.hidden = true; }, 3800);
}

function signOut(message = "") {
  generation++;
  state.token = null;
  state.user = null;
  sessionStorage.removeItem("smartbook-admin-token");
  if (dialog.open) dialog.close();
  loginScreen(message);
}

function displayError(error) {
  if (error.status === 401) signOut("Phiên đăng nhập đã hết hạn.");
  return error.name === "TimeoutError" ? "Máy chủ phản hồi quá lâu. Hãy thử lại." :
    error instanceof RequestError ? error.message : "Không kết nối được với máy chủ SmartBook.";
}

function brand() {
  return '<div class="brand"><span class="brandmark">' + icon("book") + '</span><div>SmartBook<small>Quản trị</small></div></div>';
}

function loginScreen(message) {
  app.innerHTML = '<div class="login"><aside class="login-aside">' + brand() +
    '<h2>Quản lý thư viện SmartBook</h2></aside><main class="login-main" id="content"><form class="form-grid" id="login">' +
    '<h1>Đăng nhập</h1><label class="field">Email<input class="input" name="email" type="email" autocomplete="username" required></label>' +
    '<label class="field">Mật khẩu<input class="input" name="password" type="password" autocomplete="current-password" required></label>' +
    '<p class="error" role="alert"' + (message ? "" : " hidden") + ">" + safe(message) + '</p><button class="button primary">Đăng nhập</button></form></main></div>';
}

async function loadUser() {
  const user = await api("/users/me");
  if (user.role?.toLowerCase() !== "admin" || !user.is_active) {
    throw new RequestError(403, "Trang này dành cho quản trị viên SmartBook.");
  }
  state.user = user;
}

function shell(view, content) {
  const nav = Object.entries(views).map(([id, spec]) =>
    '<a href="#' + id + '"' + (view === id ? ' aria-current="page"' : "") + '>' + icon(spec[2]) + safe(spec[0]) + "</a>"
  ).join("");
  const date = new Intl.DateTimeFormat("vi-VN", {day:"numeric",month:"long",year:"numeric",timeZone:"Asia/Bangkok"}).format(new Date());
  app.innerHTML = '<div class="shell"><aside class="rail">' + brand() + '<nav aria-label="Quản trị">' + nav +
    '</nav><div class="rail-meta"><span>' + safe(state.user.email) + '</span><button type="button" data-action="logout">Đăng xuất</button></div></aside>' +
    '<main class="main" id="content" tabindex="-1"><header class="topline"><div><h1>' + safe(views[view][0]) +
    '</h1><p>' + safe(views[view][1]) + '</p></div><span class="date">' + safe(date) + '</span></header>' +
    '<div id="view">' + content + '</div></main></div>';
}

function cover(book) {
  const image = book.cover_url ?
    '<img loading="lazy" alt="" width="34" height="47" src="' + safe(url("/books/" + encodeURIComponent(book.id) + "/cover")) + '">' : "";
  return '<span class="cover" aria-hidden="true">' + icon("book") + image + '</span>';
}

app.addEventListener("error", (event) => {
  if (event.target.matches(".cover img")) event.target.remove();
}, true);

function miniBook(book) {
  return '<div class="mini-book">' + cover(book) + '<div><strong title="' + safe(book.title) + '">' + safe(book.title) +
    '</strong><small>' + safe(book.author) + '</small></div></div>';
}

function metric(label, value, glyph) {
  return '<div class="metric"><div class="metric-label">' + icon(glyph) + safe(label) +
    '</div><strong>' + safe(value) + '</strong></div>';
}

function plot(rows) {
  const span = Math.ceil(rows.length / 12);
  const totalOrders = rows.reduce((sum, row) => sum + row.orders, 0);
  const groups = [];
  for (let i = 0; i < rows.length; i += span) {
    const range = rows.slice(i, i + span);
    groups.push({...range[0], orders:range.reduce((sum, row) => sum + row.orders, 0)});
  }
  rows = groups;
  const peak = Math.max(4, ...rows.map((row) => row.orders));
  const max = Math.ceil(peak / 4) * 4;
  const axis = Array.from({length: 5}, (_, i) => '<span>' + (max - i * max / 4) + '</span>').join("");
  const dense = rows.length > 12;
  const columns = rows.map((row, index) => {
    const date = row.date.slice(8, 10) + "/" + row.date.slice(5, 7);
    const height = Math.max(0, Math.min(100, row.orders / max * 100));
    return '<div class="column" title="' + safe(date + " · " + row.orders + " đơn") + '"><div class="barzone"><span class="bar" style="height:' +
      height + '%;opacity:' + (row.orders ? 1 : 0) + '"></span></div><time datetime="' +
      safe(row.date) + '">' + (!dense || index % Math.ceil(rows.length / 6) === 0 ? safe(date) : "") + '</time></div>';
  }).join("");
  const empty = rows.every((row) => row.orders === 0) ? '<span class="chart-empty">Chưa có đơn hàng trong kỳ.</span>' : "";
  return '<div class="chart" aria-hidden="true"><div class="axis">' + axis + '</div><div class="plot">' + columns + empty + '</div></div>' +
    '<small>' + number.format(totalOrders) + ' đơn trong kỳ' +
    (span > 1 ? ' · Mỗi cột tối đa ' + span + ' ngày' : '') + '</small>';
}

function dashboard(stats, report) {
  return '<div class="metrics">' +
    metric("Sách trong kho", number.format(stats.books), "books") +
    metric("Sách có nội dung", number.format(stats.readable), "book") +
    metric("Độc giả đã đọc", number.format(stats.readers), "users") +
    metric("Sách đã lập chỉ mục AI", number.format(stats.indexed), "dashboard") +
    '</div><div class="dashboard-grid"><section class="panel"><header class="panel-head"><h2>Đơn hàng 7 ngày</h2><a href="#reports">Xem báo cáo</a></header>' +
    plot(report.timeline) + '</section><section class="panel"><header class="panel-head"><h2>Sách mới nhập</h2><a href="#books">Xem kho sách</a></header>' +
    (stats.recent_books.map(miniBook).join("") || notice("Chưa có sách.")) +
    '</section></div><p class="notice">Đang hoạt động: ' + number.format(stats.active_users) + '/' + number.format(stats.users) + ' tài khoản.</p>';
}

function bookFields(book = {}) {
  const free = book.is_free !== false;
  return '<label class="field">Tên sách<input class="input" name="title" maxlength="300" required value="' + safe(book.title) + '"></label>' +
    '<label class="field">Tác giả<input class="input" name="author" maxlength="300" required value="' + safe(book.author) + '"></label>' +
    '<label class="field">Thể loại<input class="input" name="categories" maxlength="300" value="' + safe(book.categories) + '"></label>' +
    '<div class="split"><label class="field">Quyền đọc<select name="mode"><option value="free"' + (free ? " selected" : "") +
    '>Miễn phí</option><option value="paid"' + (!free ? " selected" : "") + '>Bản quyền</option></select></label>' +
    '<label class="field">Giá (VND)<input class="input" name="price" type="number" min="0" max="99999999" step="1" value="' +
    safe(book.price ?? 0) + '" ' + (free ? "disabled" : "required") + '></label></div>' +
    '<label class="field">Mô tả<textarea name="description" maxlength="20000" rows="4">' + safe(book.description) + '</textarea></label>';
}

function importPage() {
  return '<div class="cluster"><section class="panel"><header class="panel-head"><h2>Google Books</h2></header>' +
    '<form class="filters" id="google"><label><input class="input" name="keyword" aria-label="Tìm trên Google Books" placeholder="Tên sách, tác giả hoặc ISBN" required maxlength="250"></label>' +
    '<button class="button primary">' + icon("search") + 'Tìm sách</button></form><div id="google-results" class="results">' +
    notice("Kết quả tìm kiếm sẽ hiện tại đây.") + '</div></section><section class="panel"><header class="panel-head"><h2>Nhập thủ công</h2></header>' +
    '<form class="form-grid" id="create-book">' + bookFields() + '<p class="error" role="alert" hidden></p>' +
    '<button class="button primary">' + icon("plus") + 'Thêm sách</button></form></section></div>';
}

function tables(view, data) {
  state.records = data.items;
  const books = view === "books";
  const filter = books ? '<select name="mode" aria-label="Lọc sách">' + [
    ["","Tất cả sách"],["free","Miễn phí"],["paid","Bản quyền"],["missing","Thiếu nội dung"],
  ].map(([value,label]) => '<option value="' + value + '"' + (value === state.mode ? " selected" : "") + '>' + label + '</option>').join("") + '</select>' : "";
  const rows = data.items.map((item,index) => {
    const key = ' data-index="' + index + '"';
    if (books) {
      return '<tr><td>' + miniBook(item) + '</td><td>' + safe(item.categories || "—") +
        '</td><td>' + (item.is_free ? chip("Miễn phí") : safe(money.format(Number(item.price)))) +
        '</td><td>' + (item.content_url ? chip("Đã có HTML") : chip("Thiếu nội dung","wait")) +
        (item.indexed ? ' ' + chip("Có chỉ mục AI") : "") +
        '</td><td><button class="button small" data-action="edit"' + key + '>Quản lý</button></td></tr>';
    }
    const admin = item.role?.toLowerCase() === "admin";
    return '<tr><td><strong>' + safe(item.display_name || item.email) + '</strong>' +
      (item.display_name ? '<small>' + safe(item.email) + '</small>' : "") + '</td><td>' +
      (admin ? "Quản trị viên" : "Độc giả") + '</td><td>' + (item.is_active ? chip("Hoạt động") : chip("Đã khóa","off")) +
      '</td><td>' + (admin ? "—" : '<button class="button small' + (item.is_active ? ' danger' : '') + '" data-action="user-state"' +
        key + '>' + (item.is_active ? "Khóa tài khoản" : "Mở khóa") + '</button>') + '</td></tr>';
  }).join("");
  const maxPage = Math.max(1, Math.ceil(data.total / 15));
  return '<form class="filters" id="filter"><label><input class="input" name="q" aria-label="Từ khóa tìm kiếm" placeholder="' +
    (books ? "Tên sách, tác giả hoặc mã sách" : "Email hoặc tên hiển thị") + '" value="' + safe(state.q) + '" maxlength="250"></label>' +
    filter + '<button class="button">' + icon("search") + 'Tìm</button>' +
    (books ? '<a class="button primary" href="#import">' + icon("plus") + 'Nhập sách</a>' : "") + '</form>' +
    '<section class="panel table-panel"><div class="table-scroll' + (books ? ' catalogue-scroll' : '') + '"><table aria-label="' + (books ? "Danh sách sách" : "Danh sách người dùng") +
    '"><thead><tr>' + (books ? "<th>Sách</th><th>Thể loại</th><th>Quyền đọc</th><th>Nội dung</th>" :
      "<th>Tài khoản</th><th>Vai trò</th><th>Trạng thái</th>") + '<th>Thao tác</th></tr></thead><tbody>' + rows +
    '</tbody></table></div>' + (!rows ? notice("Không tìm thấy kết quả.") : "") + '<footer class="table-footer"><small>' +
    number.format(data.total) + ' kết quả · Trang ' + state.page + '/' + maxPage + '</small><div class="row"><button type="button" class="button small" data-action="prev"' +
    (state.page <= 1 ? " disabled" : "") + '>Trước</button><button type="button" class="button small" data-action="next"' +
    (state.page >= maxPage ? " disabled" : "") + '>Sau</button></div></footer></section>';
}

function reportPage(report) {
  state.report = report;
  const totals = report.timeline.reduce((sum, row) => ({
    orders: sum.orders + row.orders, completed: sum.completed + row.completed, amount: sum.amount + row.amount,
  }), {orders:0,completed:0,amount:0});
  const top = report.top_read.map((item) => '<div class="mini-book"><div><strong>' + safe(item.title) +
    '</strong><small>' + number.format(item.readers) + ' độc giả đã đọc</small></div></div>').join("");
  const labels = {PENDING:"Chờ thanh toán",COMPLETED:"Hoàn tất",FAILED:"Thất bại",CANCELLED:"Đã hủy",EXPIRED:"Hết hạn"};
  const statuses = Object.entries(report.statuses).map(([key,count]) => '<div class="mini-book"><div><strong>' +
    safe(labels[key] || key) + '</strong><small>' + number.format(count) + ' đơn hàng</small></div></div>').join("");
  return '<div class="filters"><label><select id="period" aria-label="Khoảng thời gian">' + [7,30,90].map((days) =>
    '<option value="' + days + '"' + (days === state.days ? " selected" : "") + '>' + days + ' ngày gần nhất</option>').join("") +
    '</select></label><button type="button" class="button primary" data-action="csv">' + icon("download") + 'Xuất CSV</button></div>' +
    '<div class="metrics">' + metric("Tổng đơn",number.format(totals.orders),"chart") +
    metric("Đơn hoàn tất",number.format(totals.completed),"dashboard") + metric("Giá trị đơn hoàn tất",money.format(totals.amount),"chart") +
    '</div><div class="dashboard-grid"><section class="panel"><h2>Số đơn theo thời gian</h2>' + plot(report.timeline) +
    '<small>Giá trị đơn bao gồm giao dịch mô phỏng.</small><details><summary>Xem số liệu từng ngày</summary><div class="table-scroll"><table><thead><tr>' +
    '<th>Ngày</th><th>Đơn hàng</th><th>Đơn hoàn tất</th><th>Giá trị</th></tr></thead><tbody>' +
    report.timeline.map((row) => '<tr><td>' + safe(row.date) + '</td><td>' + number.format(row.orders) + '</td><td>' + number.format(row.completed) +
      '</td><td>' + safe(money.format(row.amount)) + '</td></tr>').join("") + '</tbody></table></div></details></section>' +
    '<section class="panel"><header class="panel-head"><h2>Sách được đọc nhiều</h2></header>' +
    (top || notice("Chưa có dữ liệu đọc.")) + '<header class="panel-head"><h2>Trạng thái đơn</h2></header>' +
    (statuses || notice("Chưa có đơn hàng.")) + '</section></div>';
}

async function openView() {
  if (!state.user) return;
  const view = currentView();
  const id = ++generation;
  shell(view, notice("Đang tải…"));
  try {
    let content;
    if (view === "overview") {
      const [stats, report] = await Promise.all([api("/admin/overview"), api("/admin/reports?days=7")]);
      content = dashboard(stats, report);
    } else if (view === "import") {
      content = importPage();
    } else if (view === "reports") {
      const data = await api("/admin/reports?days=" + state.days);
      if (id === generation) content = reportPage(data);
    } else {
      const query = new URLSearchParams({page:state.page,q:state.q});
      if (view === "books") query.set("mode",state.mode);
      const data = await api("/admin/" + view + "?" + query);
      if (id === generation) content = tables(view, data);
    }
    if (id === generation) document.querySelector("#view").innerHTML = content;
  } catch (error) {
    if (id !== generation) return;
    const message = displayError(error);
    const target = document.querySelector("#view");
    if (target) target.innerHTML = notice(message,true) + '<button class="button" data-action="reload">Thử lại</button>';
  }
}

function payload(form) {
  const data = new FormData(form);
  const free = data.get("mode") === "free";
  return {title:data.get("title"),author:data.get("author"),categories:data.get("categories") || null,
    description:data.get("description") || null,is_free:free,price:free ? 0 : data.get("price")};
}

function openDialog(title, body) {
  dialog.innerHTML = '<h2 id="dialog-title">' + safe(title) + '</h2>' + body;
  if (!dialog.open) dialog.showModal();
}

const closeButton = '<button type="button" class="button" data-action="close">Đóng</button>';

function editBook(book) {
  openDialog(book.title,
    '<form class="form-grid" id="edit-book" data-id="' + safe(book.id) + '">' + bookFields(book) +
    '<p class="error" role="alert" hidden></p><div class="row">' +
    '<button type="button" class="button small" data-action="sync" data-id="' + safe(book.id) + '">Đồng bộ Gutenberg</button>' +
    (book.content_url ? '<button type="button" class="button small" data-action="index" data-id="' + safe(book.id) +
      '">Lập chỉ mục AI</button>' : '') +
    '<button type="button" class="button small" data-action="debug" data-id="' + safe(book.id) +
    '" data-indexed="' + Boolean(book.indexed) + '">Kiểm tra tìm kiếm AI</button>' +
    '<button type="button" class="button small danger" data-action="delete" data-id="' + safe(book.id) + '">Xóa sách</button></div>' +
    '<div class="dialog-actions">' + closeButton + '<button class="button primary">Lưu thay đổi</button></div></form>');
}

function confirmAction(title, explanation, handler) {
  openDialog(title, '<p>' + safe(explanation) + '</p><p class="error" role="alert" hidden></p>' +
    '<div class="dialog-actions">' + closeButton + '<button id="confirm" class="button primary">Xác nhận</button></div>');
  dialog.querySelector("#confirm").addEventListener("click", async (event) => {
    const button = event.currentTarget;
    button.disabled = true;
    try { await handler(); dialog.close(); openView(); }
    catch (error) { showInline(dialog, displayError(error)); }
    finally { button.disabled = false; }
  });
}

function showInline(parent, message) {
  const output = parent.querySelector(".error");
  if (output) { output.hidden = false; output.textContent = message; }
}

function showIndexJob(bookId) {
  openDialog("Lập chỉ mục AI", '<p id="index-status" role="status">Đang tải trạng thái…</p>' +
    '<div class="dialog-actions">' + closeButton +
    '<button type="button" class="button primary" id="start-index" hidden>Bắt đầu</button></div>');
  const status = dialog.querySelector("#index-status");
  const start = dialog.querySelector("#start-index");
  const endpoint = "/admin/books/" + bookId + "/index-job";
  const active = () => dialog.open && status.isConnected;

  function render(job) {
    if (!active()) return;
    start.hidden = true;
    switch (job.state) {
      case "queued":
      case "running":
        status.textContent = job.state === "queued"
          ? "Đang chờ đến lượt xử lý."
          : "Đang xử lý nội dung. Bạn có thể đóng hộp thoại và quay lại xem.";
        setTimeout(refresh, 2500);
        break;
      case "completed":
        status.textContent = "Đã lập chỉ mục " + number.format(job.total_chunks) + " đoạn.";
        start.textContent = "Lập lại chỉ mục";
        start.hidden = false;
        openView();
        break;
      case "failed":
        status.textContent = job.detail || "Lập chỉ mục chưa thành công.";
        start.textContent = "Thử lại";
        start.hidden = false;
        break;
      default:
        status.textContent = "Tác vụ sẽ chạy nền. Lần đầu tải mô hình có thể mất vài phút.";
        start.textContent = "Bắt đầu";
        start.hidden = false;
    }
  }

  async function refresh() {
    if (!active()) return;
    try {
      render(await api(endpoint));
    } catch (error) {
      if (!active()) return;
      status.textContent = displayError(error);
      if (active()) setTimeout(refresh, 5000);
    }
  }

  start.addEventListener("click", async () => {
    start.disabled = true;
    try {
      render(await api(endpoint, {method:"POST"}));
    } catch (error) {
      if (active()) status.textContent = displayError(error);
    } finally {
      start.disabled = false;
    }
  });
  refresh();
}

function goToBooks() {
  if (currentView() === "books") openView();
  else location.hash = "books";
}

function exportCsv() {
  if (!state.report) return;
  const lines = ["Ngày,Số đơn,Đơn hoàn tất,Giá trị đơn hoàn tất (VND)", ...state.report.timeline.map(
    (row) => [row.date,row.orders,row.completed,row.amount].join(","))];
  const href = URL.createObjectURL(new Blob(["\ufeff" + lines.join("\r\n")],{type:"text/csv;charset=utf-8"}));
  const link = document.createElement("a");
  link.href = href;
  link.download = "smartbook-bao-cao-" + state.days + "-ngay.csv";
  link.click();
  setTimeout(() => URL.revokeObjectURL(href),1000);
}

document.addEventListener("change", (event) => {
  if (event.target.id === "period") {
    state.days = Number(event.target.value);
    openView();
  } else if (event.target.matches("select[name=mode]") && event.target.form.elements.price) {
    const paid = event.target.value === "paid";
    const price = event.target.form.elements.price;
    price.disabled = !paid;
    price.required = paid;
    price.min = paid ? "1" : "0";
  }
});

document.addEventListener("submit", async (event) => {
  const form = event.target;
  event.preventDefault();
  const data = new FormData(form);
  const button = event.submitter || form.querySelector("button:not([type])");
  if (button?.disabled) return;
  if (button) button.disabled = true;
  const output = form.querySelector(".error");
  if (output) output.hidden = true;
  try {
    switch (form.id) {
      case "login": {
        const credentials = new URLSearchParams({username:data.get("email"),password:data.get("password")});
        const login = await api("/login",{method:"POST",body:credentials});
        state.token = login.access_token;
        await loadUser();
        sessionStorage.setItem("smartbook-admin-token",state.token);
        await openView();
        break;
      }
      case "filter":
        state.q = String(data.get("q") || "").trim();
        state.mode = data.get("mode") || "";
        state.page = 1;
        await openView();
        break;
      case "google": {
        const results = document.querySelector("#google-results");
        results.innerHTML = notice("Đang tìm…");
        try {
          state.results = await api("/admin/books/search/google?" + new URLSearchParams({keyword:data.get("keyword"),max_results:12}));
          results.innerHTML = state.results.map((book,index) => '<div class="result"><div><strong>' + safe(book.title) +
            '</strong><small>' + safe(book.author) + '</small></div><button class="button small" data-action="import" data-index="' +
            index + '">Nhập sách</button></div>').join("") || notice("Không tìm thấy sách.");
        } catch (error) { results.innerHTML = notice(displayError(error),true); }
        break;
      }
      case "create-book":
        await api("/admin/books",{method:"POST",body:payload(form)});
        showToast("Đã thêm sách vào danh mục.");
        goToBooks();
        break;
      case "edit-book":
        await api("/admin/books/" + encodeURIComponent(form.dataset.id),{method:"PUT",body:payload(form)});
        dialog.close();
        showToast("Đã lưu thông tin sách.");
        await openView();
        break;
      case "sync-book":
        await api("/admin/books/" + encodeURIComponent(form.dataset.id) + "/sync-gutenberg/" + encodeURIComponent(data.get("gutenberg")),
          {method:"POST"});
        dialog.close();
        showToast("Đã đồng bộ nội dung sách.");
        await openView();
        break;
      case "debug-book": {
        const results = form.querySelector("#debug-results");
        const question = String(data.get("question") || "").trim();
        if (!question) {
          showInline(form, "Hãy nhập câu hỏi để kiểm tra.");
          break;
        }
        results.innerHTML = notice("Đang tìm đoạn liên quan…");
        try {
          const response = await api("/admin/books/" + encodeURIComponent(form.dataset.id) +
            "/search-debug", {method:"POST", body:{question}, timeout:90000});
          const matches = response.results || [];
          results.innerHTML = matches.length
            ? '<p>Tìm thấy ' + number.format(response.chunks_found) + ' đoạn liên quan.</p><ol>' +
              matches.map((match) => '<li><strong>Đoạn ' + safe(match.chunk_index + 1) +
                '</strong><p>' + safe(match.preview) + '</p></li>').join("") + '</ol>'
            : notice("Chưa tìm thấy đoạn phù hợp.");
        } catch (error) {
          results.replaceChildren();
          throw error;
        }
        break;
      }
    }
  } catch (error) {
    if (form.id === "login") signOut(error instanceof RequestError ? error.message : displayError(error));
    else showInline(form, displayError(error));
  } finally {
    if (button) button.disabled = false;
  }
});

document.addEventListener("click", async (event) => {
  const target = event.target.closest("[data-action]");
  if (!target) return;
  const action = target.dataset.action;
  const record = state.records[Number(target.dataset.index)];
  const bookId = encodeURIComponent(target.dataset.id || "");
  switch (action) {
    case "logout": signOut(); break;
    case "reload": openView(); break;
    case "close": dialog.close(); break;
    case "edit": if (record) editBook(record); break;
    case "prev": state.page = Math.max(1,state.page - 1); openView(); break;
    case "next": state.page++; openView(); break;
    case "csv": exportCsv(); break;
    case "sync":
      openDialog("Đồng bộ nội dung", '<form class="form-grid" id="sync-book" data-id="' + safe(target.dataset.id) +
        '"><label class="field">Mã Project Gutenberg<input class="input" name="gutenberg" type="number" min="1" max="999999999" required></label>' +
        '<p class="error" role="alert" hidden></p><div class="dialog-actions">' + closeButton +
        '<button class="button primary">Đồng bộ</button></div></form>');
      break;
    case "delete":
      confirmAction("Xóa sách?", "Ấn phẩm sẽ bị xóa khỏi danh mục.", async () => {
        await api("/admin/books/" + bookId,{method:"DELETE"});
        showToast("Đã xóa sách.");
      });
      break;
    case "index":
      showIndexJob(bookId);
      break;
    case "debug": {
      const indexed = target.dataset.indexed === "true";
      openDialog("Kiểm tra tìm kiếm AI",
        '<form class="form-grid" id="debug-book" data-id="' + safe(target.dataset.id) + '">' +
        (indexed ? '<label class="field">Câu hỏi thử<input class="input" name="question" maxlength="500" required></label>' :
          '<p>Sách này chưa có chỉ mục AI. Hãy lập chỉ mục trước khi kiểm tra.</p>') +
        '<p class="error" role="alert" hidden></p><div id="debug-results" aria-live="polite"></div>' +
        '<div class="dialog-actions">' + closeButton +
        (indexed ? '<button class="button primary">Tìm đoạn liên quan</button>' : '') + '</div></form>');
      break;
    }
    case "user-state":
      if (!record) break;
      confirmAction(record.is_active ? "Khóa tài khoản?" : "Mở khóa tài khoản?", record.email, async () => {
        await api("/admin/users/" + encodeURIComponent(record.id) + "/status",{
          method:"PATCH",body:{is_active:!record.is_active},
        });
        showToast(record.is_active ? "Đã khóa tài khoản." : "Đã mở khóa tài khoản.");
      });
      break;
    case "import": {
      const book = state.results[Number(target.dataset.index)];
      if (!book || target.disabled) break;
      target.disabled = true;
      try {
        await api("/admin/books/import/" + encodeURIComponent(book.id),{method:"POST"});
        target.textContent = "Đã nhập";
        showToast("Đã nhập sách vào danh mục.");
      } catch (error) {
        target.disabled = false;
        showToast(displayError(error));
      }
      break;
    }
  }
});

window.addEventListener("hashchange", () => {
  if (location.hash === "#content") return;
  state.q = "";
  state.mode = "";
  state.page = 1;
  openView();
});

if (state.token) {
  app.innerHTML = '<main class="main" id="content">' + notice("Đang tải phiên quản trị…") + '</main>';
  loadUser().then(openView).catch((error) => signOut(displayError(error)));
} else {
  loginScreen("");
}
