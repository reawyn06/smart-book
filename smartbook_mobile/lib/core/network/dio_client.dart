import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';

class DioClient {
  late final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  DioClient() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _getBaseUrl(),
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
        responseType: ResponseType.json,
      ),
    );

    // Interceptor: Tự động bắt lại các request để gắn Token trước khi gửi đi
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Đọc JWT Token từ bộ nhớ an toàn (Secure Storage)
          final token = await _storage.read(key: 'access_token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options); 
        },
        onError: (DioException e, handler) async {
          // Nếu Backend trả về lỗi 401 (Unauthorized - Hết hạn token)
          if (e.response?.statusCode == 401) {
            print("Token đã hết hạn hoặc không hợp lệ!");
            // TODO: Triển khai logic gọi API Refresh Token hoặc đẩy về màn Login
          }
          return handler.next(e);
        },
      ),
    );
  }

  // Hàm tự động chọn IP cấu hình tùy theo môi trường chạy
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://127.0.0.1:8000';
    }
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  String _getBaseUrl() => baseUrl;

  Dio get dio => _dio;
}