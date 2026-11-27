import '../models/book.dart';

abstract class BookRepository {
  Future<List<Book>> getBooks({int skip = 0, int limit = 20});
}