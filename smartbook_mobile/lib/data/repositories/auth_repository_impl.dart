import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;
  final FlutterSecureStorage secureStorage;

  AuthRepositoryImpl({
    required this.remoteDataSource,
    required this.secureStorage,
  });

  @override
  Future<void> login(String email, String password) async {
    // 1. Lấy token từ API
    final token = await remoteDataSource.login(email, password);
    // 2. Lưu token an toàn vào máy
    await secureStorage.write(key: 'access_token', value: token);
  }

  @override
  Future<void> register(String email, String password) async {
    await remoteDataSource.register(email, password);
  }

  @override
  Future<void> logout() async {
    // Xóa token khi đăng xuất
    await secureStorage.delete(key: 'access_token');
  }

  @override
  Future<bool> isLoggedIn() async {
    // Kiểm tra xem máy có đang lưu token không
    final token = await secureStorage.read(key: 'access_token');
    return token != null;
  }
}