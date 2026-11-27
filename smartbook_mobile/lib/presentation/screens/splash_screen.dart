import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../viewmodels/auth_view_model.dart';
import 'login_screen.dart';
import 'main_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Ngay khi màn hình vừa hiện lên, lập tức gọi hàm kiểm tra
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final authViewModel = context.read<AuthViewModel>();
    final isLoggedIn = await authViewModel.checkAuthStatus();

    if (mounted) {
      if (isLoggedIn) {
        // Đã đăng nhập -> Vào thẳng Home
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const MainScreen()),
        );
      } else {
        // Chưa đăng nhập -> Ra màn hình Login
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      // Dùng màu chủ đạo (xanh pastel) làm nền toàn màn hình
      backgroundColor: AppColors.brandMain,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Icon cuốn sách lớn màu trắng
            Icon(Icons.menu_book_rounded, size: 100, color: AppColors.white),
            SizedBox(height: 24),
            // Tên ứng dụng
            Text(
              'SmartBook',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.bold,
                color: AppColors.white,
                letterSpacing: 2,
              ),
            ),
            SizedBox(height: 48),
            // Vòng xoay tải dữ liệu màu trắng
            CircularProgressIndicator(
              color: AppColors.white,
            ),
          ],
        ),
      ),
    );
  }
}