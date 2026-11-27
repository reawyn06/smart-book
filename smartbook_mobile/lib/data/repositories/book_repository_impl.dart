import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';
import '../datasources/book_remote_data_source.dart';

class BookRepositoryImpl implements BookRepository {
  final BookRemoteDataSource remoteDataSource;

  BookRepositoryImpl({required this.remoteDataSource});

  @override
  Future<List<Book>> getBooks({int skip = 0, int limit = 20}) async {
    return await remoteDataSource.getBooks(skip: skip, limit: limit);
  }
}