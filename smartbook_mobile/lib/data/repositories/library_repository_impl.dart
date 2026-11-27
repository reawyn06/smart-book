import '../../domain/models/library_item.dart';
import '../../domain/repositories/library_repository.dart';
import '../datasources/library_remote_data_source.dart';

class LibraryRepositoryImpl implements LibraryRepository {
  final LibraryRemoteDataSource remoteDataSource;

  LibraryRepositoryImpl({required this.remoteDataSource});

  @override
  Future<List<LibraryItem>> getMyLibrary({String? status, bool? isFavorite}) {
    return remoteDataSource.getMyLibrary(status: status, isFavorite: isFavorite);
  }

  @override
  Future<void> addToLibrary(String bookId, {String status = 'Reading'}) {
    return remoteDataSource.addToLibrary(bookId, status: status);
  }

  @override
  Future<bool> toggleFavorite(String bookId) {
    return remoteDataSource.toggleFavorite(bookId);
  }

  @override
  Future<void> updateProgress(String bookId, double progress) {
    return remoteDataSource.updateProgress(bookId, progress);
  }

  @override
  Future<void> removeFromLibrary(String bookId) {
    return remoteDataSource.removeFromLibrary(bookId);
  }
}
