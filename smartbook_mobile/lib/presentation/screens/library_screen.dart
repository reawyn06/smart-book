import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../data/datasources/offline_reading_store.dart';
import '../../domain/models/book.dart';
import '../viewmodels/library_view_model.dart';
import '../widgets/book_cover_widget.dart';
import 'reader_screen.dart';
import 'offline_books_screen.dart';

/// Màn hình Tủ sách cá nhân (Library / Bookshelf) theo chuẩn thiết kế Apple Books.
/// Triết lý không gian: Một phòng trưng bày kỹ thuật số ngăn nắp, thuần khiết và tĩnh lặng.
/// - Lưới tỷ lệ vàng 3 cột (Golden Aspect-Ratio Grid): Bìa sách khóa chặt tỷ lệ 2:3.
/// - Chuyển đổi linh hoạt giữa Lưới 3 cột mỹ thuật và Danh sách biên tập (Editorial List).
/// - Thanh lọc con nhộng (Pill Segmented Controls) lơ lửng êm ái.
/// - Định danh hoàn toàn bằng khoảng trắng (Whitespace Structure), không viền thô.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _isGridView = true; // Mặc định hiển thị Lưới 3 cột mỹ thuật

  @override
  void initState() {
    super.initState();
    ReadingCadenceService.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LibraryViewModel>().fetchLibrary();
    });
  }

  int _estimateRemainingMinutes(int percent) {
    final remainingRatio = ((100 - percent).clamp(1, 100)) / 100.0;
    return (remainingRatio * 45).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Consumer<LibraryViewModel>(
          builder: (context, vm, child) {
            final totalCount = vm.items.length;
            final readingCount = vm.items
                .where((e) => e.percent > 0 && e.readingProgress > 0)
                .length;
            final favCount = vm.items.where((e) => e.isFavorite).length;

            return CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // 1. Header chuẩn Apple Books: Tiêu đề lớn "Tủ sách" + Thống kê vi mô
                SliverToBoxAdapter(
                  child: _buildEditorialHeader(
                    totalCount: totalCount,
                    readingCount: readingCount,
                    favCount: favCount,
                    colors: colors,
                  ),
                ),

                if (OfflineReadingStore.supported)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: ListTile(
                        leading: Icon(Icons.download_done_rounded, color: colors.primary),
                        title: const Text('Sách đọc offline'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(builder: (_) => const OfflineBooksScreen()),
                        ),
                      ),
                    ),
                  ),

                // 2. Thanh điều khiển con nhộng (Pill Segmented Controls) & Công cụ chuyển View
                SliverToBoxAdapter(
                  child: _buildPillControls(vm, colors),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),

                // 3. Nội dung tủ sách (Loading / Error / Empty / Lưới 3 cột / Danh sách biên tập)
                if (vm.isLoading)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(
                        color: colors.primary,
                        strokeWidth: 2.0,
                      ),
                    ),
                  )
                else if (vm.errorMessage != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              vm.errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.textMain, fontSize: 14),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: () => vm.fetchLibrary(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colors.primary,
                                side: BorderSide(color: colors.primary),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: const Text('Tải lại'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (vm.filteredItems.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(vm.currentFilter, colors),
                  )
                else if (_isGridView)
                  // Lưới tỷ lệ vàng 3 cột (3-Column Golden Aspect-Ratio Grid)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 164,
                        childAspectRatio: 0.56,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 22,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final item = vm.filteredItems[index];
                          final book = item.book ??
                              Book(
                                id: item.bookId,
                                title: 'Ấn phẩm #${item.bookId}',
                                author: 'Đang đồng bộ...',
                                price: 0,
                                isFree: true,
                                isPurchased: true,
                              );
                          return _buildGridBookItem(item, book, vm, colors);
                        },
                        childCount: vm.filteredItems.length,
                      ),
                    ),
                  )
                else
                  // Danh sách biên tập (Editorial List)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final item = vm.filteredItems[index];
                          final book = item.book ??
                              Book(
                                id: item.bookId,
                                title: 'Ấn phẩm #${item.bookId}',
                                author: 'Đang đồng bộ...',
                                price: 0,
                                isFree: true,
                                isPurchased: true,
                              );
                          return _buildListBookItem(item, book, vm, colors);
                        },
                        childCount: vm.filteredItems.length,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Tiêu đề báo chí truyền thống + Thống kê vi mô
  Widget _buildEditorialHeader({
    required int totalCount,
    required int readingCount,
    required int favCount,
    required AppThemeColors colors,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 12,
        children: [
          Text(
            'Tủ sách',
            style: TextStyle(
              fontFamily: AppTypography.serifFamily,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              height: 1.12,
              color: colors.textMain,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildInlineStat('$totalCount', 'ẤN PHẨM', colors),
              const SizedBox(width: 14),
              _buildInlineStat('$readingCount', 'ĐANG ĐỌC', colors),
              const SizedBox(width: 14),
              _buildInlineStat('$favCount', 'ĐÁNH DẤU', colors),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInlineStat(String value, String label, AppThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTypography.serifFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: colors.textMain,
            height: 1.1,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.sansFamily,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }

  /// Thanh lọc con nhộng (Pill Segmented Controls) & Công cụ chuyển View (Lưới / Danh sách)
  Widget _buildPillControls(LibraryViewModel vm, AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          // Các chip lọc con nhộng cuộn ngang
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _buildPillFilterTab('Tất cả', 'ALL', vm, colors),
                  const SizedBox(width: 8),
                  _buildPillFilterTab('Đang đọc', 'Reading', vm, colors),
                  const SizedBox(width: 8),
                  _buildPillFilterTab('Hoàn thành', 'Completed', vm, colors),
                  const SizedBox(width: 8),
                  _buildPillFilterTab('Đánh dấu', 'Favorite', vm, colors),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Nút chuyển chế độ hiển thị Lưới 3 cột / Danh sách
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() {
                _isGridView = !_isGridView;
              });
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.isDark
                      ? const Color(0xFF27272A)
                      : const Color(0xFFE5E7EB),
                  width: 0.8,
                ),
              ),
              child: Icon(
                _isGridView ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
                size: 18,
                color: colors.textMain,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Nút sắp xếp
          PopupMenuButton<String>(
            tooltip: 'Sắp xếp ấn phẩm',
            color: colors.surface,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colors.isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB),
                width: 0.8,
              ),
            ),
            onSelected: (val) {
              HapticFeedback.lightImpact();
              vm.setSortBy(val);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'PROGRESS_DESC',
                child: Text(
                  'Tiến độ giảm dần (% ↓)',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 13,
                    color: colors.textMain,
                    fontWeight: vm.sortBy == 'PROGRESS_DESC'
                        ? FontWeight.w700
                        : FontWeight.normal,
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'PROGRESS_ASC',
                child: Text(
                  'Tiến độ tăng dần (% ↑)',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 13,
                    color: colors.textMain,
                    fontWeight: vm.sortBy == 'PROGRESS_ASC'
                        ? FontWeight.w700
                        : FontWeight.normal,
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'TITLE_ASC',
                child: Text(
                  'Tên tác phẩm (A → Z)',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 13,
                    color: colors.textMain,
                    fontWeight: vm.sortBy == 'TITLE_ASC'
                        ? FontWeight.w700
                        : FontWeight.normal,
                  ),
                ),
              ),
            ],
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.isDark
                      ? const Color(0xFF27272A)
                      : const Color(0xFFE5E7EB),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.sort_rounded,
                size: 18,
                color: colors.textMain,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillFilterTab(
    String label,
    String key,
    LibraryViewModel vm,
    AppThemeColors colors,
  ) {
    final isSelected = vm.currentFilter == key;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (vm.currentFilter != key) {
          HapticFeedback.lightImpact();
        }
        vm.setFilter(key);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? (colors.isDark ? const Color(0xFF27272A) : const Color(0xFF1E293B))
              : (colors.isDark ? const Color(0xFF18181B) : const Color(0xFFF3F4F6)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? (colors.isDark ? const Color(0xFF3F3F46) : const Color(0xFF1E293B))
                : Colors.transparent,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.sansFamily,
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : colors.textMain,
          ),
        ),
      ),
    );
  }

  /// Item trong Lưới 3 cột tỷ lệ vàng (Golden Aspect-Ratio Grid)
  Widget _buildGridBookItem(
    dynamic item,
    Book book,
    LibraryViewModel vm,
    AppThemeColors colors,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReaderScreen(book: book)),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bìa sách khóa tỷ lệ 2:3 với vạch tiến độ vi mô nép sát dưới đáy
          Expanded(
            child: Stack(
              children: [
                Hero(
                  tag: 'book_cover_${book.id}_grid',
                  child: BookCoverWidget(
                    coverUrl: book.coverUrl,
                    title: book.title,
                    author: book.author,
                    width: double.infinity,
                    height: double.infinity,
                    hasSpineCrease: true,
                    progressRatio: item.normalizedProgress,
                  ),
                ),
                // Biểu tượng bookmark nếu được đánh dấu yêu thích
                if (item.isFavorite)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.bookmark_rounded,
                        size: 13,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Tên sách Serif thanh lịch
          Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.serifFamily,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: colors.textMain,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),

          // Tác giả & % tiến độ vi mô
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 11,
                    color: colors.textMuted,
                  ),
                ),
              ),
              if (item.percent > 0)
                Text(
                  '${item.percent}%',
                  style: TextStyle(
                    fontFamily: AppTypography.sansFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Item trong Danh sách biên tập (Editorial List)
  Widget _buildListBookItem(
    dynamic item,
    Book book,
    LibraryViewModel vm,
    AppThemeColors colors,
  ) {
    final remainingMins = _estimateRemainingMinutes(item.percent);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.isDark
              ? const Color(0xFF27272A)
              : const Color(0xFFE5E7EB),
          width: 0.8,
        ),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ReaderScreen(book: book)),
          );
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bìa sách chuẩn 2:3 (64x96 px)
            BookCoverWidget(
              coverUrl: book.coverUrl,
              title: book.title,
              author: book.author,
              width: 64,
              height: 96,
              hasSpineCrease: true,
            ),
            const SizedBox(width: 16),

            // Nội dung biên tập
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.serifFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                            color: colors.textMain,
                            height: 1.25,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          vm.toggleFavorite(item.bookId);
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 4),
                          child: Icon(
                            item.isFavorite
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 20,
                            color: item.isFavorite
                                ? const Color(0xFFF59E0B)
                                : colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.sansFamily,
                      fontSize: 12.5,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Vạch tiến độ và thời gian còn lại
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.percent >= 95
                            ? 'ĐÃ HOÀN THÀNH'
                            : 'Còn ~$remainingMins phút đọc',
                        style: TextStyle(
                          fontFamily: AppTypography.sansFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: colors.textMuted,
                        ),
                      ),
                      Text(
                        '${item.percent}%',
                        style: TextStyle(
                          fontFamily: AppTypography.sansFamily,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2.5),
                    child: LinearProgressIndicator(
                      value: item.normalizedProgress,
                      minHeight: 3,
                      backgroundColor: colors.isDark
                          ? const Color(0xFF27272A)
                          : const Color(0xFFE5E7EB),
                      valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String filter, AppThemeColors colors) {
    String message = 'Chưa có ấn phẩm trong tủ sách.';
    if (filter == 'Reading') message = 'Bạn chưa có ấn phẩm nào đang đọc dở.';
    if (filter == 'Completed') message = 'Chưa có ấn phẩm nào hoàn thành 100%.';
    if (filter == 'Favorite') message = 'Chưa có ấn phẩm nào được đánh dấu yêu thích.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 48,
              color: colors.textMuted.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.serifFamily,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.textMain,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Hãy khám phá và lưu những tác phẩm bạn yêu thích.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.sansFamily,
                fontSize: 13,
                color: colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
