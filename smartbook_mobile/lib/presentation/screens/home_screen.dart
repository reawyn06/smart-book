import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/book.dart';
import '../viewmodels/home_view_model.dart';
import '../viewmodels/library_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../viewmodels/theme_view_model.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/habit_bento_grid.dart';
import '../widgets/hero_focal_card.dart';
import '../widgets/reading_goal_ring.dart';
import '../widgets/profile_avatar.dart';
import 'book_detail_screen.dart';
import 'reader_screen.dart';
import 'search_screen.dart';

/// Màn hình Trang chủ ("Đang đọc" — Reading Now) theo ngôn ngữ thiết kế Apple Books.
/// Triết lý: Tôn vinh hành vi đọc dở với thẻ tâm điểm thị giác, khối Bento nhịp điệu đọc,
/// hàng sách "Muốn đọc" thanh lịch và tiêu đề lớn mang phong cách báo chí truyền thống.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _mainSection = 'ALL';
  String _subCategory = 'ALL';

  static const List<Map<String, String>> _mainSections = [
    {'key': 'ALL', 'label': 'Tất cả'},
    {'key': 'FREE', 'label': 'Miễn phí'},
    {'key': 'PAID', 'label': 'Bản quyền'},
  ];

  static const List<Map<String, String>> _subCategories = [
    {'key': 'ALL', 'label': 'Tất cả'},
    {'key': 'Kinh điển', 'label': 'Kinh điển'},
    {'key': 'Tâm lý', 'label': 'Tâm lý'},
    {'key': 'Phiêu lưu', 'label': 'Phiêu lưu'},
  ];

  @override
  void initState() {
    super.initState();
    ReadingCadenceService.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<HomeViewModel>().fetchBooks();
      context.read<LibraryViewModel>().fetchLibrary();
    });
  }

  List<Book> _filterBooks(List<Book> books) {
    List<Book> baseList = books;
    if (_mainSection == 'FREE') {
      return baseList.where((b) => b.isFree || b.price <= 0).toList();
    }
    if (_mainSection == 'PAID') {
      return baseList.where((b) => !b.isFree && b.price > 0).toList();
    }

    // Khi ở tab 'Tất cả' -> Có thể lọc sâu hơn bằng _subCategory
    if (_subCategory == 'ALL') {
      return baseList;
    }
    final kw = _subCategory.toLowerCase();
    return baseList.where((b) {
      final cat = (b.categories ?? '').toLowerCase();
      final desc = (b.description ?? '').toLowerCase();
      return cat.contains(kw) || desc.contains(kw);
    }).toList();
  }

  String _formatPrice(double price) {
    final intVal = price.toInt();
    final str = intVal.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(str[i]);
    }
    return '${buffer.toString()}đ';
  }

  String _bookPriceLabel(Book book) {
    if (book.isFree) return 'Miễn phí';
    if (context.read<HomeViewModel>().ownsBook(book.id)) return 'Đã mua';
    return _formatPrice(book.price);
  }

  @override
  Widget build(BuildContext context) {
    final homeVm = context.watch<HomeViewModel>();
    final libVm = context.watch<LibraryViewModel>();
    final colors = AppTheme.colorsOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: _buildContent(homeVm, libVm, colors),
      ),
    );
  }

  Widget _buildContent(HomeViewModel homeVm, LibraryViewModel libVm, AppThemeColors colors) {
    if (homeVm.isLoading) {
      return Center(
        child: CircularProgressIndicator(
          color: colors.primary,
          strokeWidth: 2.0,
        ),
      );
    }

    if (homeVm.errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                homeVm.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMain, fontSize: 14),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => homeVm.fetchBooks(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.primary, width: 1.0),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                child: const Text('Tải lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (homeVm.books.isEmpty) {
      return Center(
        child: Text(
          'Chưa có ấn phẩm khả dụng.',
          style: TextStyle(color: colors.textMuted, fontSize: 14),
        ),
      );
    }

    // Lọc cuốn sách đang đọc gần nhất
    final activeReadings = libVm.items
        .where((e) => e.percent > 0 && e.readingProgress > 0 && e.book != null)
        .toList()
      ..sort((a, b) => b.readingProgress.compareTo(a.readingProgress));

    final currentReading = activeReadings.isNotEmpty ? activeReadings.first : null;
    final featuredBook = homeVm.books.where((book) => book.isFree).firstOrNull;
    final featuredId = currentReading?.bookId ?? featuredBook?.id;
    final wantToReadBooks = homeVm.books
        .where((book) => book.id != featuredId)
        .take(6)
        .toList();
    final filteredBooks = _filterBooks(homeVm.books);

    return RefreshIndicator(
      color: colors.primary,
      backgroundColor: colors.surface,
      onRefresh: () async {
        await homeVm.fetchBooks();
        await libVm.fetchLibrary();
        await ReadingCadenceService.load();
      },
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _buildHomeHeader(colors),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 10)),

          // 2. VÙNG "TIẾP TỤC": Thẻ ngang tinh giản nếu có sách đang đọc
          if (currentReading != null) ...[
            SliverToBoxAdapter(
              child: _buildContinueReadingSection(
                currentReading.book!,
                currentReading.normalizedProgress,
                libVm,
                colors,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ] else if (featuredBook != null) ...[
            SliverToBoxAdapter(
              child: HeroFocalCard(
                book: featuredBook,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => BookDetailScreen(book: featuredBook)),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],

          // 3. VÙNG "MUỐN ĐỌC >": Kèm dòng "Sách bạn sẽ muốn đọc tiếp theo." + Tùy chọn ... & Miễn phí / Giá
          SliverToBoxAdapter(
            child: _buildWantToReadSection(wantToReadBooks, colors),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),

          // 4. VÙNG "KHÁM PHÁ ẤN PHẨM" (Kệ sách trượt ngang có bộ lọc phân vùng [Tất cả | Miễn phí | Bản quyền])
          SliverToBoxAdapter(
            child: _buildDiscoveryShelfSection(filteredBooks, colors),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),

          // 5. VÙNG "KHÁM PHÁ THÊM": Các thẻ chủ đề lớn với cụm bìa sách xếp lớp nổi khối (Chuẩn Apple Books)
          SliverToBoxAdapter(
            child: _buildExploreMoreCards(homeVm.books, colors),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 36)),

          // 6. VÙNG CUỐI TRANG: "MỤC TIÊU ĐỌC SÁCH" & "CHUỖI DUY TRÌ" (Đặt ở đáy trang chuẩn Apple Books)
          SliverToBoxAdapter(
            child: _buildBottomReadingGoalsSection(colors),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  Widget _buildHomeHeader(AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Trang chủ',
                  style: TextStyle(
                    fontFamily: AppTypography.serifFamily,
                    fontSize: MediaQuery.sizeOf(context).width < 360 ? 26 : 34,
                    fontWeight: FontWeight.w700,
                    height: 1.12,
                    color: colors.textMain,
                  ),
                ),
              ),
              const SizedBox(
                width: 48,
                height: 48,
                child: Center(child: ReadingGoalRing(size: 36)),
              ),
              IconButton(
                tooltip: colors.isDark ? 'Bật giao diện sáng' : 'Bật giao diện tối',
                onPressed: context.read<ThemeViewModel>().toggleTheme,
                icon: Icon(colors.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
              ),
              Consumer<ProfileViewModel>(
                builder: (context, vm, _) => IconButton(
                  tooltip: 'Mở hồ sơ',
                  onPressed: widget.onOpenProfile,
                  icon: ProfileAvatar(
                    name: vm.profile?.displayName,
                    imageUrl: vm.profile?.avatarUrl,
                    size: 34,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.textMain,
              backgroundColor: colors.surface,
              minimumSize: const Size(double.infinity, 48),
              alignment: Alignment.centerLeft,
              side: BorderSide(color: colors.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Row(
              children: [
                Icon(Icons.search_rounded, size: 21),
                SizedBox(width: 10),
                Flexible(child: Text('Tìm sách hoặc tác giả')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContinueReadingSection(
    Book book,
    double normalizedProgress,
    LibraryViewModel libVm,
    AppThemeColors colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Đang đọc',
            style: TextStyle(
              fontFamily: AppTypography.serifFamily,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: colors.textMain,
            ),
          ),
        ),
        const SizedBox(height: 12),
        HeroFocalCard(
          book: book,
          progress: normalizedProgress,
          onTap: () async {
            HapticFeedback.lightImpact();
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ReaderScreen(book: book)),
            );
            if (mounted) {
              libVm.fetchLibrary();
              ReadingCadenceService.load();
            }
          },
          onMoreTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
            );
          },
        ),
      ],
    );
  }

  /// Khu vực "Muốn Đọc >" với dòng chú thích "Sách bạn sẽ muốn đọc tiếp theo."
  /// và thông tin giá/miễn phí kèm nút ... tùy chọn tương tác thông minh
  Widget _buildWantToReadSection(List<Book> books, AppThemeColors colors) {
    if (books.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'Gợi ý đọc',
                      style: TextStyle(
                        fontFamily: AppTypography.serifFamily,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: colors.textMain,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: colors.textMuted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 252,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final book = books[index];
              return _buildWantToReadBookItem(book, colors);
            },
          ),
        ),
      ],
    );
  }

  /// Thẻ sách trong "Muốn Đọc": Bìa sách 2:3, tên tác phẩm Serif, hiển thị giá/miễn phí và nút ... tương tác
  Widget _buildWantToReadBookItem(Book book, AppThemeColors colors) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
        );
      },
      child: SizedBox(
        width: 122,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bìa sách chuẩn 2:3 nguyên bản
            BookCoverWidget(
              coverUrl: book.coverUrl,
              title: book.title,
              author: book.author,
              width: 122,
              height: 183,
              hasSpineCrease: true,
            ),
            const SizedBox(height: 8),

            // Tựa sách Serif ngắn gọn
            Text(
              book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.serifFamily,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: colors.textMain,
              ),
            ),
            const SizedBox(height: 2),

            // Hàng trạng thái: Miễn phí / Giá tiền bên trái + Nút ... mở Action Sheet bên phải
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _bookPriceLabel(book),
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 11.5,
                    fontWeight: book.isFree ? FontWeight.w600 : FontWeight.w700,
                    color: book.isFree ? colors.textMuted : colors.primary,
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _showBookActionSheet(context, book, colors);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 19,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Action Sheet chuẩn Apple Books khi nhấn vào nút ba chấm (...) của tác phẩm
  void _showBookActionSheet(BuildContext context, Book book, AppThemeColors colors) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Thanh gạt kéo xuống
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.textMuted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Header tóm lược ấn phẩm
              Row(
                children: [
                  BookCoverWidget(
                    coverUrl: book.coverUrl,
                    title: book.title,
                    author: book.author,
                    width: 44,
                    height: 66,
                    hasSpineCrease: false,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.serifFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: colors.textMain,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          book.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.sansFamily,
                            fontSize: 13,
                            color: colors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _bookPriceLabel(book),
                          style: TextStyle(
                            fontFamily: AppTypography.sansFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: book.isFree ? colors.textMuted : colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(
                height: 1,
                color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
              ),
              const SizedBox(height: 8),

              // 1. Đọc ngay
              ListTile(
                dense: true,
                leading: Icon(Icons.menu_book_rounded, color: colors.primary),
                title: Text(
                  'Đọc tác phẩm',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: colors.textMain,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ReaderScreen(book: book)),
                  );
                },
              ),

              // 2. Chi tiết tác phẩm
              ListTile(
                dense: true,
                leading: Icon(Icons.info_outline_rounded, color: colors.textMain),
                title: Text(
                  'Xem thông tin chi tiết',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: colors.textMain,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
                  );
                },
              ),

              // 3. Lưu vào Tủ sách
              ListTile(
                dense: true,
                leading: Icon(Icons.bookmark_add_outlined, color: colors.textMain),
                title: Text(
                  'Lưu vào Tủ sách',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: colors.textMain,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    await context.read<LibraryViewModel>().addToLibrary(book.id, status: 'WantToRead');
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Đã thêm "${book.title}" vào Tủ sách.'),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  } catch (_) {}
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// Khu vực "Khám Phá Thêm" với các thẻ chủ đề xếp lớp bìa sách 3D nổi khối (Chuẩn Apple Books)
  Widget _buildExploreMoreCards(List<Book> allBooks, AppThemeColors colors) {
    final freeSample = allBooks.where((b) => b.isFree || b.price <= 0).take(2).toList();
    final paidSample = allBooks.where((b) => !b.isFree && b.price > 0).take(2).toList();
    final allSample = allBooks.take(2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Khám Phá Thêm',
            style: TextStyle(
              fontFamily: AppTypography.serifFamily,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: colors.textMain,
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Thẻ 1: Sách Miễn Phí & Văn Học
        _buildCategoryStackedCard(
          title: 'Sách Miễn Phí\n& Văn Học',
          badgeText: 'Miễn phí',
          isSelected: _mainSection == 'FREE',
          sampleBooks: freeSample,
          colors: colors,
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() {
              _mainSection = 'FREE';
              _subCategory = 'ALL';
            });
          },
        ),
        const SizedBox(height: 14),

        // Thẻ 2: Ấn Phẩm Bản Quyền & Tuyển Chọn
        _buildCategoryStackedCard(
          title: 'Ấn Phẩm\nBản Quyền',
          badgeText: 'Bản quyền',
          isSelected: _mainSection == 'PAID',
          sampleBooks: paidSample,
          colors: colors,
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() {
              _mainSection = 'PAID';
              _subCategory = 'ALL';
            });
          },
        ),
        const SizedBox(height: 14),

        // Thẻ 3: Tất Cả Thể Loại
        _buildCategoryStackedCard(
          title: 'Tất Cả\nThể Loại',
          badgeText: 'Tất cả',
          isSelected: _mainSection == 'ALL',
          sampleBooks: allSample,
          colors: colors,
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() {
              _mainSection = 'ALL';
            });
          },
        ),
      ],
    );
  }

  /// Thẻ chủ đề lớn: Tên đề mục Serif bên trái, Cụm bìa sách xếp lớp đè lên nhau bên phải
  Widget _buildCategoryStackedCard({
    required String title,
    required String badgeText,
    required bool isSelected,
    required List<Book> sampleBooks,
    required AppThemeColors colors,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 142,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.isDark ? const Color(0xFF161618) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : (colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB)),
              width: isSelected ? 1.5 : 0.85,
            ),
            boxShadow: [
              if (colors.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                )
              else
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
            ],
          ),
          child: Row(
            children: [
              // Nửa bên trái: Tên danh mục lớn font Serif + Huy hiệu phân vùng
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 12, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: AppTypography.serifFamily,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.22,
                          letterSpacing: -0.3,
                          color: colors.textMain,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.primary.withValues(alpha: 0.14)
                              : (colors.isDark ? const Color(0xFF27272A) : const Color(0xFFF3F4F6)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontFamily: AppTypography.sansFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? colors.primary : colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Nửa bên phải: Cụm 2 bìa sách xếp lớp đè lên nhau tạo hiệu ứng 3D
              SizedBox(
                width: 140,
                height: 142,
                child: Stack(
                  alignment: Alignment.centerRight,
                  clipBehavior: Clip.none,
                  children: [
                    // Bìa sau: Nghiêng nhẹ -0.04 rad lùi về bên trái
                    if (sampleBooks.isNotEmpty)
                      Positioned(
                        right: 44,
                        bottom: 4,
                        child: Transform.rotate(
                          angle: -0.04,
                          child: Container(
                            decoration: BoxDecoration(
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.22),
                                  blurRadius: 10,
                                  offset: const Offset(-2, 4),
                                ),
                              ],
                            ),
                            child: BookCoverWidget(
                              coverUrl: sampleBooks.first.coverUrl,
                              title: sampleBooks.first.title,
                              author: sampleBooks.first.author,
                              width: 68,
                              height: 102,
                              hasSpineCrease: true,
                            ),
                          ),
                        ),
                      ),

                    // Bìa trước: Đứng thẳng với bóng đổ nổi bên phải
                    Positioned(
                      right: 14,
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 14,
                              offset: const Offset(-3, 6),
                            ),
                          ],
                        ),
                        child: BookCoverWidget(
                          coverUrl: sampleBooks.length > 1
                              ? sampleBooks[1].coverUrl
                              : (sampleBooks.isNotEmpty ? sampleBooks.first.coverUrl : null),
                          title: sampleBooks.length > 1
                              ? sampleBooks[1].title
                              : (sampleBooks.isNotEmpty ? sampleBooks.first.title : 'Ấn phẩm'),
                          author: sampleBooks.length > 1
                              ? sampleBooks[1].author
                              : (sampleBooks.isNotEmpty ? sampleBooks.first.author : ''),
                          width: 76,
                          height: 114,
                          hasSpineCrease: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Khu vực "Khám Phá Ấn Phẩm" (Bán Chạy Nhất Mọi Thời Đại >): Kệ sách trượt ngang theo bộ lọc
  Widget _buildDiscoveryShelfSection(List<Book> books, AppThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Tiêu đề + Mũi tên >
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Khám phá',
                    style: TextStyle(
                      fontFamily: AppTypography.serifFamily,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: colors.textMain,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colors.textMuted,
                  ),
                ],
              ),
              Text(
                '${books.length} tác phẩm',
                style: TextStyle(
                  fontFamily: AppTypography.sansFamily,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3 Phân vùng chính: [ Tất cả | Miễn phí | Bản quyền ]
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(3.5),
            decoration: BoxDecoration(
              color: colors.isDark ? const Color(0xFF1E1E22) : const Color(0xFFF1EFEA),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: _mainSections.map((sec) {
                final isSelected = _mainSection == sec['key'];
                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_mainSection != sec['key']) {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _mainSection = sec['key']!;
                          if (_mainSection != 'ALL') {
                            _subCategory = 'ALL';
                          }
                        });
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 7.5),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (colors.isDark ? const Color(0xFF2C2C30) : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        sec['label']!,
                        style: TextStyle(
                          fontFamily: AppTypography.sansFamily,
                          fontSize: 12.5,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected ? colors.textMain : colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Khi ở chế độ 'Tất cả' -> Mở rộng các chip thể loại phụ
        if (_mainSection == 'ALL') ...[
          SizedBox(
            height: 32,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: _subCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final sub = _subCategories[index];
                final isSelected = _subCategory == sub['key'];

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (_subCategory != sub['key']) {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _subCategory = sub['key']!;
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.primary.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? colors.primary
                            : (colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB)),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      sub['label']!,
                      style: TextStyle(
                        fontFamily: AppTypography.sansFamily,
                        fontSize: 11.5,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? colors.primary : colors.textMuted,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Kệ sách trượt ngang
        if (books.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Center(
              child: Text(
                'Không có ấn phẩm phù hợp trong danh mục này.',
                style: TextStyle(
                  fontFamily: AppTypography.sansFamily,
                  fontSize: 13,
                  color: colors.textMuted,
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 275,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, index) {
                final book = books[index];
                return _buildShelfBookCard(book, colors);
              },
            ),
          ),
      ],
    );
  }

  /// Thẻ sách trên Kệ trượt ngang: Bìa sách 2:3 với bóng đổ mềm, tựa Serif 2 dòng, tác giả và giá tiền
  Widget _buildShelfBookCard(Book book, AppThemeColors colors) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
        );
      },
      child: SizedBox(
        width: 122,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Hero(
              tag: 'book_cover_${book.id}',
              child: BookCoverWidget(
                coverUrl: book.coverUrl,
                title: book.title,
                author: book.author,
                width: 122,
                height: 183,
                hasSpineCrease: true,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.serifFamily,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: colors.textMain,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.sansFamily,
                fontSize: 11,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _bookPriceLabel(book),
              style: TextStyle(
                fontFamily: AppTypography.sansFamily,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: book.isFree ? colors.textMuted : colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Khu vực cuối trang: "MỤC TIÊU ĐỌC SÁCH" & "CHUỖI DUY TRÌ" (Đặt ở đáy trang như Apple Books)
  Widget _buildBottomReadingGoalsSection(AppThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Mục Tiêu Đọc Sách',
                style: TextStyle(
                  fontFamily: AppTypography.serifFamily,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: colors.textMain,
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ReadingCadenceService.showGoalPickerModal(context),
                child: Text(
                  'Điều chỉnh',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const HabitBentoGrid(),
      ],
    );
  }
}
