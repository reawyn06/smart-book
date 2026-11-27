import '../models/library_item.dart';

abstract class LibraryRepository {
  Future<List<LibraryItem>> getMyLibrary({String? status, bool? isFavorite});
  Future<void> addToLibrary(String bookId, {String status = 'Reading'});
  Future<bool> toggleFavorite(String bookId);
  Future<void> updateProgress(String bookId, double progress);
  Future<void> removeFromLibrary(String bookId);
}
