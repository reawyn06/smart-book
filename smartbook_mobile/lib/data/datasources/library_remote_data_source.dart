import 'package:dio/dio.dart';
import '../../core/network/dio_client.dart';
import '../../domain/models/library_item.dart';

class LibraryRemoteDataSource {
  final DioClient _dioClient;

  LibraryRemoteDataSource(this._dioClient);

  Future<List<LibraryItem>> getMyLibrary({String? status, bool? isFavorite}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (status != null) queryParams['status'] = status;
      if (isFavorite != null) queryParams['is_favorite'] = isFavorite;

      final response = await _dioClient.dio.get(
        '/library/',
        queryParameters: queryParams,
      );

      final List data = response.data;
      return data.map((json) => LibraryItem.fromJson(json)).toList();
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi tải tủ sách';
      throw Exception(message);
    }
  }

  Future<void> addToLibrary(String bookId, {String status = 'Reading'}) async {
    try {
      await _dioClient.dio.post(
        '/library/add',
        data: {'book_id': bookId, 'status': status},
      );
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi thêm sách vào tủ';
      throw Exception(message);
    }
  }

  Future<bool> toggleFavorite(String bookId) async {
    try {
      final response = await _dioClient.dio.put('/library/$bookId/favorite');
      return response.data['is_favorite'] ?? false;
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi cập nhật yêu thích';
      throw Exception(message);
    }
  }

  Future<void> updateProgress(String bookId, double progress) async {
    try {
      await _dioClient.dio.put(
        '/library/$bookId/progress',
        data: {'progress': progress},
      );
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi lưu tiến độ đọc';
      throw Exception(message);
    }
  }

  Future<void> removeFromLibrary(String bookId) async {
    try {
      await _dioClient.dio.delete('/library/$bookId');
    } on DioException catch (e) {
      final message = e.response?.data?['detail'] ?? e.message ?? 'Lỗi xóa sách khỏi tủ';
      throw Exception(message);
    }
  }
}
