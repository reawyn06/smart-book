import 'package:flutter/foundation.dart';
import '../../core/network/dio_client.dart';

class ReaderProfile {
  const ReaderProfile({
    required this.email,
    required this.role,
    this.name,
    this.bio,
    this.avatarUrl,
  });

  factory ReaderProfile.fromJson(Map<String, dynamic> json) => ReaderProfile(
    email: json['email'] as String,
    role: json['role'] as String,
    name: json['display_name'] as String?,
    bio: json['bio'] as String?,
    avatarUrl: json['avatar_url'] as String?,
  );

  final String email;
  final String role;
  final String? name;
  final String? bio;
  final String? avatarUrl;

  String get displayName => name ?? email.split('@').first;
}

class ProfileViewModel extends ChangeNotifier {
  final _dio = DioClient().dio;

  ReaderProfile? profile;
  bool isLoading = true;
  bool _disposed = false;

  Future<void> load() async {
    isLoading = true;
    notifyListeners();
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/me');
      profile = ReaderProfile.fromJson(response.data!);
    } catch (_) {
      // The account screen offers a retry when profile data is unavailable.
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> save({String? name, String? bio, String? avatarUrl}) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/users/me',
      data: {'display_name': name, 'bio': bio, 'avatar_url': avatarUrl},
    );
    profile = ReaderProfile.fromJson(response.data!);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
