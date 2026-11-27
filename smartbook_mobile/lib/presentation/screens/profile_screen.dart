import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/network/dio_client.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/book.dart';
import '../viewmodels/auth_view_model.dart';
import '../viewmodels/home_view_model.dart';
import '../viewmodels/library_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../viewmodels/theme_view_model.dart';
import 'library_screen.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'reader_screen.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/profile_avatar.dart';

/// Màn hình Tài khoản & Hồ sơ độc giả (Reader Profile) theo chuẩn phong cách Apple Books.
/// Triết lý không gian: "Không gian suy tưởng cá nhân", nơi độc giả nhìn lại hành trình trưởng thành qua trang sách.
/// - Bảng vinh danh độc giả (Celebration Banner): Đúc kết số giờ đọc, số lượng tác phẩm bằng chữ số mảnh khảnh nghệ thuật.
/// - Cấu trúc đảo lồng (Inset Grouped Architecture): Toàn bộ các thiết lập được gom vào các khối đảo bo tròn 18px.
/// - Vạch ngăn phân cấp thị giác thụt lề (Indented Dividers): Thụt lề indent: 56, endIndent: 16.
class ProfileScreen extends StatefulWidget {
  final void Function(String filter)? onNavigateToLibrary;

  const ProfileScreen({super.key, this.onNavigateToLibrary});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    ReadingCadenceService.load();
  }

  Future<void> _editProfile(ProfileViewModel viewModel) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(viewModel: viewModel)),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu hồ sơ.')),
      );
    }
  }

  void _openLibraryFilter(BuildContext context, String filter) {
    if (widget.onNavigateToLibrary != null) {
      widget.onNavigateToLibrary!(filter);
    } else {
      context.read<LibraryViewModel>().setFilter(filter);
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LibraryScreen()),
      );
    }
  }

  void _showLogoutDialog(BuildContext context) {
    final colors = AppTheme.colorsOf(context);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Đăng xuất',
          style: TextStyle(
            fontFamily: AppTypography.serifFamily,
            fontWeight: FontWeight.w700,
            color: colors.textMain,
            fontSize: 19,
          ),
        ),
        content: Text(
          'Bạn muốn kết thúc phiên làm việc hiện tại trên thiết bị này?',
          style: TextStyle(
            fontFamily: AppTypography.sansFamily,
            color: colors.textMuted,
            fontSize: 14,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'Hủy',
              style: TextStyle(
                fontFamily: AppTypography.sansFamily,
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await context.read<AuthViewModel>().logout();
              if (context.mounted) {
                context.read<HomeViewModel>().clearPurchases();
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text(
              'Đăng xuất',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Book? _resolveBook(BuildContext context, String bookId) {
    final homeBooks = context.read<HomeViewModel>().books;
    for (final b in homeBooks) {
      if (b.id == bookId) return b;
    }
    final libItems = context.read<LibraryViewModel>().items;
    for (final item in libItems) {
      if (item.bookId == bookId && item.book != null) return item.book;
    }
    return null;
  }

  void _showPurchaseHistoryModal(BuildContext context) {
    final colors = AppTheme.colorsOf(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.65,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                width: 0.8,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4.5,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: colors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BẢN QUYỀN SỐ',
                          style: TextStyle(
                            fontFamily: AppTypography.sansFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Lịch sử mua tác phẩm',
                          style: TextStyle(
                            fontFamily: AppTypography.serifFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: colors.textMain,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.textMuted),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(
                  height: 1,
                  color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: FutureBuilder(
                    future: DioClient().dio.get('/payments/my-purchases'),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(
                          child: CircularProgressIndicator(
                            color: colors.primary,
                            strokeWidth: 2.0,
                          ),
                        );
                      }
                      if (snapshot.hasError || !snapshot.hasData) {
                        return Center(
                          child: Text(
                            'Chưa thể tải lịch sử giao dịch.',
                            style: TextStyle(
                              fontFamily: AppTypography.sansFamily,
                              color: colors.textMuted,
                            ),
                          ),
                        );
                      }
                      final list = (snapshot.data?.data is List)
                          ? snapshot.data!.data as List
                          : [];
                      if (list.isEmpty) {
                        return Center(
                          child: Text(
                            'Bạn chưa phát sinh giao dịch mua bản quyền nào.',
                            style: TextStyle(
                              fontFamily: AppTypography.sansFamily,
                              color: colors.textMuted,
                            ),
                          ),
                        );
                      }
                      return ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, idx) {
                          final item = list[idx] as Map<String, dynamic>;
                          final bookId = item['book_id']?.toString() ?? '';
                          final orderId = item['order_id']?.toString() ?? '';
                          final shortOrder = orderId.length > 8
                              ? orderId.substring(0, 8).toUpperCase()
                              : orderId;
                          final purchasedAt =
                              item['purchased_at']?.toString().split('T').first ?? '';

                          final rawBook = item['book'] as Map<String, dynamic>?;
                          final resolvedBook = _resolveBook(this.context, bookId) ??
                              (rawBook != null ? Book.fromJson(rawBook) : null);
                          final displayTitle = resolvedBook?.title ??
                              rawBook?['title']?.toString() ??
                              'Ấn phẩm #${bookId.length > 6 ? bookId.substring(0, 6) : bookId}';
                          final displayAuthor =
                              resolvedBook?.author ??
                              rawBook?['author']?.toString() ??
                              'Bản quyền vĩnh viễn';
                          final coverUrl = resolvedBook?.coverUrl ??
                              rawBook?['cover_url']?.toString();

                          return GestureDetector(
                            onTap: resolvedBook != null
                                ? () {
                                    Navigator.pop(ctx);
                                    Navigator.push(
                                      this.context,
                                      MaterialPageRoute(
                                        builder: (_) => ReaderScreen(book: resolvedBook),
                                      ),
                                    );
                                  }
                                : null,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: colors.isDark
                                      ? const Color(0xFF27272A)
                                      : const Color(0xFFE5E7EB),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  BookCoverWidget(
                                    coverUrl: coverUrl,
                                    title: displayTitle,
                                    author: displayAuthor,
                                    width: 46,
                                    height: 69,
                                    borderRadius: BorderRadius.circular(6),
                                    hasSpineCrease: true,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          displayTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: AppTypography.serifFamily,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.5,
                                            color: colors.textMain,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          displayAuthor,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: AppTypography.sansFamily,
                                            color: colors.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Mã GD: #$shortOrder • $purchasedAt',
                                          style: TextStyle(
                                            fontFamily: AppColors.monoFont,
                                            fontSize: 10,
                                            color: colors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: colors.textMuted,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileVm = context.watch<ProfileViewModel>();
    final profile = profileVm.profile;
    final email = profile?.email ?? '';
    final libVm = context.watch<LibraryViewModel>();
    final totalBooks = libVm.items.length;
    final readingBooks =
        libVm.items.where((e) => e.percent > 0 && e.readingProgress > 0).length;
    final favBooks = libVm.items.where((e) => e.isFavorite).length;
    final completedBooks = libVm.items.where((e) => e.percent >= 95).length;

    final colors = AppTheme.colorsOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header lớn phong cách Apple Books
              Text(
                'Tài khoản',
                style: TextStyle(
                  fontFamily: AppTypography.serifFamily,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  height: 1.12,
                  color: colors.textMain,
                ),
              ),
              const SizedBox(height: 20),

              // 1. BẢNG VINH DANH ĐỘC GIẢ (Celebration Banner & Light-weight Numerals)
              _buildCelebrationBanner(
                displayName: profile?.displayName ?? 'Độc giả',
                email: email,
                role: profile?.role == 'Admin' ? 'Quản trị viên' : 'Độc giả',
                avatarUrl: profile?.avatarUrl,
                bio: profile?.bio,
                profileAction: profile != null
                    ? TextButton.icon(
                        onPressed: () => _editProfile(profileVm),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Chỉnh sửa hồ sơ'),
                      )
                    : profileVm.isLoading
                        ? const LinearProgressIndicator()
                        : TextButton(
                            onPressed: profileVm.load,
                            child: const Text('Tải lại hồ sơ'),
                          ),
                completedBooks: completedBooks,
                totalBooks: totalBooks,
                readingBooks: readingBooks,
                favBooks: favBooks,
                colors: colors,
              ),
              const SizedBox(height: 26),

              // 2. KHỐI ĐẢO: HOẠT ĐỘNG ĐỌC SÁCH & BẢN QUYỀN (Inset Grouped Card)
              _buildSectionHeader('HOẠT ĐỘNG ĐỌC SÁCH', colors),
              const SizedBox(height: 10),
              _buildInsetGroup(
                colors: colors,
                children: [
                  _buildMenuItem(
                    icon: Icons.bookmarks_outlined,
                    title: 'Tủ sách cá nhân',
                    onTap: () => _openLibraryFilter(context, 'ALL'),
                    colors: colors,
                  ),
                  _buildMenuItem(
                    icon: Icons.auto_stories_outlined,
                    title: 'Ấn phẩm đang đọc',
                    onTap: () => _openLibraryFilter(context, 'Reading'),
                    colors: colors,
                  ),
                  _buildMenuItem(
                    icon: Icons.bookmark_border_rounded,
                    title: 'Danh mục đánh dấu',
                    onTap: () => _openLibraryFilter(context, 'Favorite'),
                    colors: colors,
                  ),
                  _buildMenuItem(
                    icon: Icons.receipt_long_outlined,
                    title: 'Lịch sử mua bản quyền',
                    onTap: () => _showPurchaseHistoryModal(context),
                    colors: colors,
                  ),
                ],
              ),
              const SizedBox(height: 26),

              // 3. KHỐI ĐẢO: GIAO DIỆN & HIỂN THỊ (Dark Mode Switch)
              _buildSectionHeader('GIAO DIỆN & HIỂN THỊ', colors),
              const SizedBox(height: 10),
              _buildInsetGroup(
                colors: colors,
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        colors.isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                        color: colors.primary,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      'Chế độ ban đêm (Dark Mode)',
                      style: TextStyle(
                        fontFamily: AppTypography.serifFamily,
                        fontWeight: FontWeight.w700,
                        color: colors.textMain,
                        fontSize: 15,
                      ),
                    ),
                    trailing: Switch.adaptive(
                      value: colors.isDark,
                      activeThumbColor: colors.primary,
                      onChanged: (_) {
                        HapticFeedback.lightImpact();
                        context.read<ThemeViewModel>().toggleTheme();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),

              // 4. KHỐI ĐẢO: HỆ THỐNG
              _buildSectionHeader('HỆ THỐNG', colors),
              const SizedBox(height: 10),
              _buildInsetGroup(
                colors: colors,
                children: [
                  _buildMenuItem(
                    icon: Icons.shield_outlined,
                    title: 'Tài khoản xác thực',
                    subtitle: email,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(email.isEmpty ? 'Chưa tải được hồ sơ.' : email),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    colors: colors,
                  ),
                  _buildMenuItem(
                    icon: Icons.info_outline_rounded,
                    title: 'Phiên bản',
                    subtitle: '1.0.0',
                    onTap: () {
                      showAboutDialog(
                        context: context,
                        applicationName: 'SmartBook',
                        applicationVersion: '1.0.0',
                        children: const [
                          Text(
                            'Nền tảng đọc sách điện tử cao cấp theo chuẩn thiết kế Apple Books.',
                          ),
                        ],
                      );
                    },
                    colors: colors,
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // 6. NÚT ĐĂNG XUẤT BO TRÒN THANH LỊCH
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(
                      color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                      width: 0.85,
                    ),
                    backgroundColor: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => _showLogoutDialog(context),
                  child: Text(
                    'Đăng xuất tài khoản',
                    style: TextStyle(
                      fontFamily: AppTypography.sansFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.red.shade700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Bảng vinh danh độc giả (Celebration Banner) với số giờ đọc và tác phẩm đã hoàn thành
  Widget _buildCelebrationBanner({
    required String displayName,
    required String email,
    required String role,
    required String? avatarUrl,
    required String? bio,
    required Widget profileAction,
    required int completedBooks,
    required int totalBooks,
    required int readingBooks,
    required int favBooks,
    required AppThemeColors colors,
  }) {
    return ValueListenableBuilder<ReadingCadenceData>(
      valueListenable: ReadingCadenceService.notifier,
      builder: (context, cadence, _) {
        final annualHours =
            ((completedBooks * 3.5) + (cadence.todayMinutes / 60.0)).toStringAsFixed(1);

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
              width: 0.85,
            ),
            boxShadow: [
              if (!colors.isDark)
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
            ],
          ),
          child: Column(
            children: [
              // Hàng thông tin đại diện
              Row(
                children: [
                  ProfileAvatar(name: displayName, imageUrl: avatarUrl, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.serifFamily,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: colors.textMain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.sansFamily,
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      role.toUpperCase(),
                      style: TextStyle(
                        fontFamily: AppTypography.sansFamily,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              if (bio != null && bio.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(bio, style: TextStyle(color: colors.textMuted)),
                  ),
                ),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: profileAction),
              const SizedBox(height: 8),
              Divider(
                height: 1,
                thickness: 0.6,
                color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
              ),
              const SizedBox(height: 18),

              // 3 Chỉ số vinh danh bằng chữ số mảnh khảnh nghệ thuật (Light-weight Numerals)
              Row(
                children: [
                  Expanded(
                    child: _buildCelebrationMetric(
                      numeral: annualHours,
                      unit: 'GIỜ ĐỌC',
                      subtitle: 'TRONG NĂM',
                      colors: colors,
                    ),
                  ),
                  Container(
                    width: 0.8,
                    height: 48,
                    color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                  ),
                  Expanded(
                    child: _buildCelebrationMetric(
                      numeral: '$completedBooks',
                      unit: 'TÁC PHẨM',
                      subtitle: 'ĐÃ THẨM THẤU',
                      colors: colors,
                    ),
                  ),
                  Container(
                    width: 0.8,
                    height: 48,
                    color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                  ),
                  Expanded(
                    child: _buildCelebrationMetric(
                      numeral: '${cadence.streakDays}',
                      unit: 'NGÀY CHUỖI',
                      subtitle: 'NHỊP ĐỌC LIÊN TỤC',
                      colors: colors,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCelebrationMetric({
    required String numeral,
    required String unit,
    required String subtitle,
    required AppThemeColors colors,
  }) {
    return Column(
      children: [
        Text(
          numeral,
          style: TextStyle(
            fontFamily: AppTypography.serifFamily,
            fontSize: 28,
            fontWeight: FontWeight.w300, // Chữ số mảnh khảnh nghệ thuật
            letterSpacing: -0.5,
            color: colors.textMain,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          unit,
          style: TextStyle(
            fontFamily: AppTypography.sansFamily,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: colors.primary,
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(
            fontFamily: AppTypography.sansFamily,
            fontSize: 8.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }

  /// Khối đảo Inset Group bo tròn 18px với vạch ngăn phân cách thụt lề
  Widget _buildInsetGroup({
    required List<Widget> children,
    required AppThemeColors colors,
  }) {
    final List<Widget> content = [];
    for (int i = 0; i < children.length; i++) {
      content.add(children[i]);
      if (i < children.length - 1) {
        content.add(
          Divider(
            height: 1,
            thickness: 0.7,
            indent: 56, // Thụt lề theo lề chữ chuẩn Apple Inset Grouped
            endIndent: 16,
            color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
          ),
        );
      }
    }

    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
          width: 0.85,
        ),
      ),
      child: Column(
        children: content,
      ),
    );
  }

  Widget _buildSectionHeader(String title, AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: AppTypography.sansFamily,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: colors.textMuted,
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    required AppThemeColors colors,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: colors.primary, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: AppTypography.serifFamily,
          fontWeight: FontWeight.w700,
          color: colors.textMain,
          fontSize: 15,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(
                fontFamily: AppTypography.sansFamily,
                fontSize: 12,
                color: colors.textMuted,
              ),
            )
          : null,
      trailing: Icon(Icons.chevron_right_rounded, color: colors.textMuted, size: 20),
    );
  }
}
