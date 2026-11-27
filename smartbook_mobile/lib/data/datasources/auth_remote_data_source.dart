import 'package:dio/dio.dart';
import '../../core/network/dio_client.dart';

class AuthRemoteDataSource {
  final DioClient _dioClient;

  AuthRemoteDataSource(this._dioClient);

  // Gọi API Đăng nhập
  Future<String> login(String email, String password) async {
    try {
      final response = await _dioClient.dio.post(
        '/login',
        data: {
          'username': email,
          'password': password,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType, // Chuẩn xác định dạng FastAPI cần
        ),
      );
      return response.data['access_token']; 
    } catch (e) {
      String msg = 'Đăng nhập thất bại';
      if (e is DioException) {
        if (e.response?.data != null && e.response?.data is Map && e.response!.data.containsKey('detail')) {
          msg = e.response!.data['detail'].toString();
        } else if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
          msg = 'Không thể kết nối tới máy chủ (Cổng 8000). Vui lòng đảm bảo Backend đang chạy.';
        } else {
          msg = e.message ?? 'Lỗi kết nối máy chủ';
        }
      }
      throw Exception(msg);
    }
  }

  // Gọi API Đăng ký
  Future<void> register(String email, String password) async {
    try {
      await _dioClient.dio.post('/register', data: {
        'email': email,
        'password': password,
      });
    } catch (e) {
      throw Exception('Đăng ký thất bại: $e');
    }
  }
}