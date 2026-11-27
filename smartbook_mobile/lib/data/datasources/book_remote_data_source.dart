import '../../core/network/dio_client.dart';
import '../../domain/models/book.dart';

class BookRemoteDataSource {
  final DioClient _dioClient;

  BookRemoteDataSource(this._dioClient);

  Future<List<Book>> getBooks({int skip = 0, int limit = 20}) async {
    try {
      final response = await _dioClient.dio.get(
        '/books',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      
      final List<dynamic> data = response.data;
      return data.map((json) => Book.fromJson(json)).toList();
    } catch (e) {
      print('Lỗi tải danh sách sách: $e');
      throw Exception('Không thể tải dữ liệu sách');
    }
  }
}