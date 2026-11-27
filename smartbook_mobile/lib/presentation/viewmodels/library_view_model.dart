import 'package:flutter/material.dart';
import '../../data/datasources/offline_reading_store.dart';
import '../../domain/models/library_item.dart';
import '../../domain/repositories/library_repository.dart';

class LibraryViewModel extends ChangeNotifier {
  final LibraryRepository _libraryRepository;
  final _offline = OfflineReadingStore.instance;
  bool _syncingProgress = false;
  bool _syncRequested = false;

  LibraryViewModel({required LibraryRepository libraryRepository})
      : _libraryRepository = libraryRepository;

  List<LibraryItem> _items = [];
  List<LibraryItem> get items => _items;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String _currentFilter = 'ALL'; // ALL, Reading, Completed, Favorite
  String get currentFilter => _currentFilter;

  String _sortBy = 'PROGRESS_DESC'; // PROGRESS_DESC, TITLE_ASC, PROGRESS_ASC
  String get sortBy => _sortBy;

  void setSortBy(String sortMode) {
    _sortBy = sortMode;
    notifyListeners();
  }

  List<LibraryItem> get filteredItems {
    List<LibraryItem> result;
    if (_currentFilter == 'Reading') {
      // Sách đang đọc: > 0% và < 95%
      result = _items
          .where((item) => item.percent > 0 && item.percent < 95)
          .toList();
    } else if (_currentFilter == 'Completed') {
      result = _items.where((item) => item.percent >= 95).toList();
    } else if (_currentFilter == 'Favorite') {
      result = _items.where((item) => item.isFavorite).toList();
    } else {
      result = List<LibraryItem>.from(_items);
    }

    result.sort((a, b) {
      if (_sortBy == 'TITLE_ASC') {
        final titleA = (a.book?.title ?? '').toLowerCase();
        final titleB = (b.book?.title ?? '').toLowerCase();
        return titleA.compareTo(titleB);
      } else if (_sortBy == 'PROGRESS_ASC') {
        final cmp = a.percent.compareTo(b.percent);
        if (cmp != 0) return cmp;
        return (a.book?.title ?? '').toLowerCase().compareTo((b.book?.title ?? '').toLowerCase());
      } else {
        // Mặc định (PROGRESS_DESC): Ưu tiên sách có % đọc cao lên đầu, nếu cùng % thì ưu tiên Yêu thích rồi xếp A-Z
        final cmp = b.percent.compareTo(a.percent);
        if (cmp != 0) return cmp;
        if (a.isFavorite != b.isFavorite) {
          return a.isFavorite ? -1 : 1;
        }
        return (a.book?.title ?? '').toLowerCase().compareTo((b.book?.title ?? '').toLowerCase());
      }
    });

    return result;
  }

  void setFilter(String filter) {
    _currentFilter = filter;
    notifyListeners();
  }

  Future<void> fetchLibrary() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _items = await _libraryRepository.getMyLibrary();
      await syncOfflineProgress();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> toggleFavorite(String bookId) async {
    try {
      final isFav = await _libraryRepository.toggleFavorite(bookId);
      final index = _items.indexWhere((element) => element.bookId == bookId);
      if (index != -1) {
        _items[index].isFavorite = isFav;
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> updateProgress(String bookId, double progress) async {
    try {
      final account = await _offline.account();
      if (account != null && await _offline.recordProgress(account, bookId, progress)) {
        _setProgress(bookId, progress);
        await syncOfflineProgress();
        return;
      }
    } catch (_) {
      // Keep saving online when the local cache is unavailable.
    }
    try {
      await _libraryRepository.updateProgress(bookId, progress);
      _setProgress(bookId, progress);
    } catch (e) {
      debugPrint('Lỗi cập nhật tiến độ: $e');
    }
  }

  void _setProgress(String bookId, double progress) {
    final index = _items.indexWhere((item) => item.bookId == bookId);
    if (index < 0) return;
    _items[index].readingProgress = progress;
    notifyListeners();
  }

  Future<void> syncOfflineProgress() async {
    if (_syncingProgress) {
      _syncRequested = true;
      return;
    }
    _syncingProgress = true;
    try {
      final account = await _offline.account();
      if (account == null) return;
      do {
        _syncRequested = false;
        for (final item in await _offline.pending(account)) {
          if (await _offline.account() != account) return;
          await _libraryRepository.updateProgress(item.bookId, item.progress);
          await _offline.markSynced(account, item);
          _setProgress(item.bookId, item.progress);
        }
      } while (_syncRequested);
    } catch (_) {
      // Pending progress can be retried when the app returns online.
    } finally {
      _syncingProgress = false;
    }
  }

  Future<bool> removeFromLibrary(String bookId) async {
    try {
      await _libraryRepository.removeFromLibrary(bookId);
      _items.removeWhere((element) => element.bookId == bookId);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> addToLibrary(String bookId, {String status = 'Reading'}) async {
    try {
      await _libraryRepository.addToLibrary(bookId, status: status);
      await fetchLibrary();
    } catch (e) {
      debugPrint('Lỗi thêm vào thư viện: $e');
    }
  }
}
