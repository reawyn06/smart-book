import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'package:smartbook_mobile/domain/models/book.dart';
import '../viewmodels/home_view_model.dart';
import 'book_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  static const List<String> _quickKeywords = [
    'Arthur Conan Doyle',
    'Jane Austen',
    'Franz Kafka',
    'Fitzgerald',
    'Herman Melville',
    'Oscar Wilde',
    'Sherlock Holmes',
    'Frankenstein',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        context.read<HomeViewModel>().searchBooks(query);
      }
    });
  }

  void _applyQuickKeyword(String keyword) {
    _searchController.text = keyword;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: keyword.length),
    );
    setState(() {});
    context.read<HomeViewModel>().searchBooks(keyword);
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

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<HomeViewModel>();
    final colors = AppTheme.colorsOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: colors.background,
              padding: const EdgeInsets.fromLTRB(12, 12, 20, 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Quay lại',
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: colors.textMain,
                    ),
                    onPressed: () {
                      viewModel.clearSearch();
                      Navigator.pop(context);
                    },
                  ),
                  Expanded(
                    child: Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: colors.isDark ? colors.surfaceElevated : const Color(0xFFF3EFE8),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.border, width: 0.8),
                      ),
                      child: TextField(
                        controller: _searchController,
                        autofocus: true,
                        style: TextStyle(fontSize: 14, color: colors.textMain),
                        decoration: InputDecoration(
                          hintText: 'Tra cứu tác phẩm, tác giả...',
                          hintStyle: TextStyle(color: colors.textMuted, fontSize: 13.5),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: colors.textMuted,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Xóa từ khóa',
                                  icon: Icon(Icons.close_rounded, size: 17, color: colors.textMuted),
                                  onPressed: () {
                                    _searchController.clear();
                                    viewModel.clearSearch();
                                    setState(() {});
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onChanged: (val) {
                          setState(() {});
                          _onSearchChanged(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.7, color: colors.border),
            Expanded(
              child: viewModel.isSearching
                  ? Center(
                      child: CircularProgressIndicator(
                        color: colors.primary,
                        strokeWidth: 2,
                      ),
                    )
                  : viewModel.searchError != null
                      ? _buildErrorState(viewModel.searchError!, colors)
                      : _searchController.text.trim().isEmpty
                          ? _buildInitialDiscoveryState(viewModel.books, colors)
                          : viewModel.searchResults.isEmpty
                              ? _buildEmptyState(colors)
                              : _buildResultList(viewModel.searchResults, colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialDiscoveryState(List<Book> allBooks, AppThemeColors colors) {
    final recommended = allBooks.take(5).toList();
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TRA CỨU NHANH',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickKeywords.map((kw) {
              return InkWell(
                onTap: () => _applyQuickKeyword(kw),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    kw,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMain,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (recommended.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text(
              'ẤN PHẨM ĐỀ XUẤT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            ...recommended.map((book) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildBookTile(book, colors),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppThemeColors colors) {
    return Center(
      child: Text(
        'Không tìm thấy ấn phẩm phù hợp.',
        style: TextStyle(
          fontSize: 15,
          color: colors.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildErrorState(String message, AppThemeColors colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Text(
          message,
          style: TextStyle(color: colors.textMain, fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildResultList(List<Book> books, AppThemeColors colors) {
    final titleCounts = <(String, String), int>{};
    for (final book in books) {
      final key = (book.title.trim().toLowerCase(), book.author.trim().toLowerCase());
      titleCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      physics: const BouncingScrollPhysics(),
      itemCount: books.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final book = books[index];
        final key = (book.title.trim().toLowerCase(), book.author.trim().toLowerCase());
        return _buildBookTile(book, colors, showBookId: titleCounts[key]! > 1);
      },
    );
  }

  Widget _buildBookTile(Book book, AppThemeColors colors, {bool showBookId = false}) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BookDetailScreen(book: book),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border, width: 0.8),
        ),
        child: Row(
          children: [
            Hero(
              tag: 'search_book_${book.id}',
              child: AtmosphericBookCover(
                coverUrl: book.coverUrl,
                width: 54,
                height: 80,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppColors.serifFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      color: colors.textMain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (showBookId)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Mã ấn phẩm ${book.id}',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ),
                  Text(
                    book.isFree
                        ? 'Miễn phí'
                        : context.read<HomeViewModel>().ownsBook(book.id)
                            ? 'Đã mua'
                            : _formatPrice(book.price),
                    style: TextStyle(
                      fontFamily: AppColors.monoFont,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: book.isFree ? colors.textMuted : colors.primary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
