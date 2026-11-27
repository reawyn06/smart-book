import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'core/network/dio_client.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/auth_remote_data_source.dart';
import 'data/repositories/auth_repository_impl.dart';
import 'presentation/viewmodels/auth_view_model.dart';
import 'domain/repositories/auth_repository.dart';
import 'presentation/screens/splash_screen.dart';
import 'domain/repositories/book_repository.dart';
import 'data/repositories/book_repository_impl.dart';
import 'data/datasources/book_remote_data_source.dart';
import 'presentation/viewmodels/home_view_model.dart';
import 'data/datasources/library_remote_data_source.dart';
import 'data/repositories/library_repository_impl.dart';
import 'domain/repositories/library_repository.dart';
import 'presentation/viewmodels/library_view_model.dart';
import 'presentation/viewmodels/theme_view_model.dart';

void main() {
  // Bắt buộc phải có dòng này khi khởi tạo các thư viện Native (như Secure Storage)
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/SourceSerif4-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Source Serif 4'], license);
  });

  // 1. Khởi tạo các công cụ lõi
  final dioClient = DioClient();
  final secureStorage = const FlutterSecureStorage();
  
  // 2. Khởi tạo tầng Data
  final authRemoteDataSource = AuthRemoteDataSource(dioClient);
  final AuthRepository authRepository = AuthRepositoryImpl(
    remoteDataSource: authRemoteDataSource,
    secureStorage: secureStorage,
  );

  final bookRemoteDataSource = BookRemoteDataSource(dioClient);
  final BookRepository bookRepository = BookRepositoryImpl(
    remoteDataSource: bookRemoteDataSource,
  );

  final libraryRemoteDataSource = LibraryRemoteDataSource(dioClient);
  final LibraryRepository libraryRepository = LibraryRepositoryImpl(
    remoteDataSource: libraryRemoteDataSource,
  );

  // 3. Khởi chạy App và cung cấp ViewModel cho toàn bộ ứng dụng
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthViewModel(authRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => HomeViewModel(
            bookRepository: bookRepository,
            dioClient: dioClient,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => LibraryViewModel(libraryRepository: libraryRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => ThemeViewModel(),
        ),
      ],
      child: const SmartBookApp(),
    ),
  );
}

class SmartBookApp extends StatelessWidget {
  const SmartBookApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeVm = context.watch<ThemeViewModel>();

    return MaterialApp(
      title: 'SmartBook',
      debugShowCheckedModeBanner: false, // Tắt chữ DEBUG xấu xí ở góc màn hình
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeVm.themeMode,
      // Đặt màn hình Đăng nhập làm màn hình đầu tiên khi mở App
      home: const SplashScreen(), 
    );
  }
}
