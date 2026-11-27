import 'package:flutter/material.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthViewModel extends ChangeNotifier {
  final AuthRepository _authRepository;
  
  bool _isLoading = false;
  String? _errorMessage;

  AuthViewModel(this._authRepository);

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners(); // Báo cho UI hiện vòng xoay loading

    try {
      await _authRepository.login(email, password);
      _isLoading = false;
      notifyListeners();
      return true; // Đăng nhập thành công
    } catch (e) {
      _isLoading = false;
      final rawMsg = e.toString().replaceFirst('Exception: ', '').trim();
      _errorMessage = rawMsg.isNotEmpty ? rawMsg : 'Đăng nhập thất bại. Vui lòng kiểm tra lại email hoặc mật khẩu.';
      notifyListeners();
      return false; // Đăng nhập thất bại
    }
  }
  Future<void> logout() async {
    await _authRepository.logout(); // Xóa token trong Secure Storage
    notifyListeners();
  }
  Future<bool> checkAuthStatus() async {
    // Thêm một khoảng trễ 2 giây để người dùng kịp nhìn thấy logo app cho đẹp
    await Future.delayed(const Duration(seconds: 2));
    
    // Gọi hàm isLoggedIn() từ AuthRepository mà chúng ta đã viết ở tầng Data
    return await _authRepository.isLoggedIn();
  }
  Future<bool> register(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.register(email, password);
      _isLoading = false;
      notifyListeners();
      return true; // Đăng ký thành công
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'Đăng ký thất bại. Email có thể đã tồn tại hoặc không hợp lệ.';
      notifyListeners();
      return false; // Đăng ký thất bại
    }
  }
}