import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../data/datasources/offline_reading_store.dart';
import '../../core/network/dio_client.dart';
import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';

class HomeViewModel extends ChangeNotifier {
  final BookRepository _bookRepository;
  final Dio _dio;
  final Set<String> _purchasedBooks = {};
  Future<void>? _purchaseRequest;
  int _purchaseSession = 0;

  HomeViewModel({required BookRepository bookRepository, DioClient? dioClient})
      : _bookRepository = bookRepository,
        _dio = (dioClient ?? DioClient()).dio;

  bool ownsBook(String bookId) => _purchasedBooks.contains(bookId);

  void markPurchased(String bookId) {
    if (_purchasedBooks.add(bookId)) notifyListeners();
  }

  void clearPurchases() {
    _purchaseSession++;
    _purchaseRequest = null;
    _purchasedBooks.clear();
    notifyListeners();
  }

  Future<void> refreshPurchases() =>
      _purchaseRequest ??= _loadPurchases(_purchaseSession);

  Future<void> _loadPurchases(int session) async {
    try {
      final result = await _dio.get<List<dynamic>>('/payments/my-purchases');
      if (session != _purchaseSession) return;
      final ids = (result.data ?? [])
          .whereType<Map>()
          .map((item) => item['book_id'])
          .whereType<String>();
      _purchasedBooks.addAll(ids);
      notifyListeners();
    } on DioException {
      // A purchase lookup failure should not block the catalogue.
    } finally {
      if (session == _purchaseSession) _purchaseRequest = null;
    }
  }

  // --- 1. STATE & LOGIC LẤY DANH SÁCH SÁCH ---
  List<Book> _books = [];
  List<Book> get books => _books;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<void> fetchBooks() async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final purchases = refreshPurchases();
      const pageSize = 20;
      final books = <String, Book>{};
      for (var skip = 0; ; skip += pageSize) {
        final page = await _bookRepository.getBooks(skip: skip, limit: pageSize);
        for (final book in page) {
          books[book.id] = book;
        }
        if (page.length < pageSize) break;
      }
      _books = books.values.toList();
      await purchases;
    } catch (e) {
      _errorMessage = 'Không thể tải danh sách sách. Vui lòng thử lại!';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // --- 2. STATE & LOGIC TÌM KIẾM SÁCH ---
  bool _isSearching = false;
  bool get isSearching => _isSearching;

  List<Book> _searchResults = [];
  List<Book> get searchResults => _searchResults;

  String? _searchError;
  String? get searchError => _searchError;

  Future<void> searchBooks(String query) async {
    if (query.trim().isEmpty) {
      _searchResults = [];
      _isSearching = false;
      notifyListeners();
      return;
    }

    _isSearching = true;
    _searchError = null;
    notifyListeners();

    try {
      final response = await _dio.get(
        '/books/search',
        queryParameters: {'keyword': query},
      );

      if (response.statusCode == 200) {
        final List data = response.data;
        _searchResults = data.map((json) => Book.fromJson(json)).toList();
      } else {
        _searchError = 'Không thể tải kết quả tìm kiếm';
      }
    } catch (e) {
      _searchError = 'Lỗi kết nối máy chủ: $e';
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  void clearSearch() {
    _searchResults = [];
    _searchError = null;
    _isSearching = false;
    notifyListeners();
  }

  // --- 3. STATE & LOGIC NỘI DUNG ĐỌC SÁCH (CÓ LOCAL CACHING OFFLINE P0) ---
  String? _bookContent;
  String? get bookContent => _bookContent;

  bool _isLoadingContent = false;
  bool get isLoadingContent => _isLoadingContent;

  String? _contentError;
  String? get contentError => _contentError;

  bool _isPaywall = false;
  bool get isPaywall => _isPaywall;

  Map<String, dynamic>? _paywallData;
  Map<String, dynamic>? get paywallData => _paywallData;

  double _savedProgress = 0.0;
  double get savedProgress => _savedProgress;

  Future<({String html, double progress, bool isFree})> _requestBookContent(
    String bookId,
  ) async {
    final response = await _dio.get(
      '/books/$bookId/read',
      queryParameters: {'include_content': true},
    );
    final data = response.data;
    final raw = data is Map
        ? (data['content'] ?? data['content_url'] ?? data['data'])
        : data;
    var html = raw?.toString() ?? '';
    if (html.startsWith('https://') || html.startsWith('http://')) {
      final source = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
        responseType: ResponseType.plain,
      ));
      try {
        html = (await source.get<String>(html)).data ?? '';
      } finally {
        source.close();
      }
    }
    return (
      html: html,
      progress: data is Map
          ? (double.tryParse(data['saved_progress']?.toString() ?? '') ?? 0)
          : 0.0,
      isFree: data is Map && data['is_free'] == true,
    );
  }

  Future<void> downloadForOffline(Book book) async {
    final offline = OfflineReadingStore.instance;
    final account = await offline.account();
    if (account == null || !book.isFree) throw StateError('Offline unavailable');
    final content = await _requestBookContent(book.id);
    if (!content.isFree || content.html.trim().isEmpty || await offline.account() != account) {
      throw StateError('Offline unavailable');
    }
    await offline.saveBook(account, book, content.html, content.progress);
  }

  Future<void> fetchBookContent(Book book, {bool preview = false}) async {
    final bookId = book.id;
    _contentError = null;
    _isPaywall = false;
    _paywallData = null;
    _bookContent = null;
    _savedProgress = 0;
    _isLoadingContent = true;
    notifyListeners();

    final offline = OfflineReadingStore.instance;
    if (book.isFree && !preview) {
      try {
        final account = await offline.account();
        if (account != null) {
          final cached = await offline.read(account, bookId);
          if (cached != null) {
            _bookContent = cached.html;
            _savedProgress = cached.progress;
            _isLoadingContent = false;
            notifyListeners();
            return;
          }
        }
      } catch (_) {
        // A local storage failure can still fall back to the API.
      }
    }

    // 2. Đồng bộ với Server (cập nhật tiến độ & nội dung mới nhất hoặc kiểm tra Paywall)
    try {
      final content = await _requestBookContent(bookId);
      if (content.html.trim().isEmpty) {
        _contentError = 'Nội dung sách trống.';
      } else {
        _bookContent = content.html;
        _savedProgress = content.progress;
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        _isPaywall = true;
        _bookContent = null;
        final detail = e.response?.data?['detail'];
        if (detail is Map<String, dynamic>) {
          _paywallData = detail;
        } else {
          _paywallData = {
            'error': 'PAYMENT_REQUIRED',
            'message': detail?.toString() ?? 'Sách này yêu cầu trả phí để đọc toàn bộ nội dung.',
            'book_id': bookId,
          };
        }
      } else if (_bookContent == null) {
        final data = e.response?.data;
        final detail = data is Map ? data['detail'] : null;
        _contentError = detail?.toString() ?? 'Không thể tải nội dung sách. Vui lòng thử lại.';
      }
    } catch (e) {
      if (_bookContent == null) {
        _contentError = 'Lỗi khi tải sách: $e';
      }
    } finally {
      _isLoadingContent = false;
      notifyListeners();
    }
  }
bool _isAiProcessing = false;
bool get isAiProcessing => _isAiProcessing;

String? _aiResponse;
String? get aiResponse => _aiResponse;

// 1. Gọi AI Quick Action (Giải thích / Tóm tắt / Dịch)
Future<void> processAiQuickAction({
  required String action, // 'explain', 'summarize', 'translate'
  required String selectedText,
}) async {
  if (_isAiProcessing) return;
  _isAiProcessing = true;
  _aiResponse = null;
  notifyListeners();

  try {
    final response = await _dio.post(
      '/ai/quick-action',
      data: {
        'action': action,
        'text': selectedText,
      },
    );

    if (response.statusCode == 200) {
      _aiResponse = response.data['result'] ?? response.data['message'] ?? response.data.toString();
    } else {
      _aiResponse = 'Không thể xử lý yêu cầu AI.';
    }
  } on DioException catch (e) {
    _aiResponse = e.response?.statusCode == 429
        ? 'AI đang bận. Vui lòng đợi khoảng một phút rồi thử lại.'
        : 'Không thể xử lý yêu cầu AI. Vui lòng thử lại.';
  } finally {
    _isAiProcessing = false;
    notifyListeners();
  }
}

// 2. Hỏi đáp với AI Assistant về cuốn sách (RAG Chat)
Future<String> askAiAboutBook({
  required String bookId,
  required String question,
}) async {
  try {
    final response = await _dio.post(
      '/books/$bookId/chat',
      data: {
        'question': question,
        'message': question,
      },
    );

    if (response.statusCode == 200) {
      return response.data['answer'] ??
          response.data['response'] ??
          response.data['message'] ??
          'AI không có phản hồi.';
    }
    return 'Lỗi máy chủ khi phản hồi.';
  } catch (e) {
    return 'Lỗi kết nối AI: $e';
  }
}
}
