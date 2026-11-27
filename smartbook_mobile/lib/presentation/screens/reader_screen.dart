import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:provider/provider.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/book.dart';
import '../viewmodels/home_view_model.dart';
import '../viewmodels/library_view_model.dart';

class ReaderScreen extends StatefulWidget {
  final Book book;
  final bool isPreview;

  const ReaderScreen({
    super.key,
    required this.book,
    this.isPreview = false,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final TextEditingController _chatController = TextEditingController();
  final List<Map<String, String>> _chatMessages = [];
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;
  late final DateTime _sessionStartTime;
  bool _hasRecordedCadence = false;

  // Thông số công thái học chuẩn xuất bản (Lưu bền vững P0)
  double _fontSize = 17.0;
  double _lineHeight = 1.65;
  double _horizontalMargin = 24.0; // Tùy chỉnh 20px - 32px
  String _themeMode = 'white'; // 'white' (Sáng), 'sepia' (Giấy ngà), 'dark' (Ban đêm)
  String _fontFamily = 'Georgia'; // 'Georgia' (Serif) hoặc 'sans-serif' (Sans)
  List<BookAnnotationItem> _annotations = [];

  bool _isRestoringScroll = false;
  bool _showControls = true; // Luôn hiển thị đầy đủ thanh công cụ khi vừa mở sách
  double _currentPercent = 0.0;
  double? _previousScrubPercent;
  String _lastSelectedText = '';
  final _webSelection = ValueNotifier<String>('');

  // Bộ nhớ đệm HTML đã tô màu highlight: chỉ tính lại khi nội dung / highlight / chế độ nền đổi,
  // tránh chạy regex trên toàn bộ cuốn sách mỗi lần cuộn trang (setState theo % đọc).
  String? _hlSourceCache;
  String? _hlSignatureCache;
  String _hlResultCache = '';

  String _renderedHtml(String source) {
    final isDark = _themeMode == 'dark';
    final signature = '$isDark|${_annotations.where((a) => a.type == 'quote').map((a) => '${a.id}:${a.colorKey}').join(',')}';
    if (identical(source, _hlSourceCache) || source == _hlSourceCache) {
      if (signature == _hlSignatureCache) return _hlResultCache;
    }
    _hlSourceCache = source;
    _hlSignatureCache = signature;
    _hlResultCache = ReadingCadenceService.applyHighlightsToHtml(
      source,
      _annotations,
      isDark: isDark,
    );
    return _hlResultCache;
  }

  static const List<String> _suggestedPrompts = [
    'Tóm tắt nội dung chính của tác phẩm',
    'Phân tích nhân vật trung tâm',
    'Thông điệp cốt lõi và giá trị tư tưởng',
    'Giải thích bối cảnh lịch sử của câu chuyện',
  ];

  @override
  void initState() {
    super.initState();
    _sessionStartTime = DateTime.now();
    _scrollController.addListener(_handleScroll);
    _loadSavedReaderConfig();
    _libraryViewModel = context.read<LibraryViewModel>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) await _loadBook();
    });
  }

  late final LibraryViewModel _libraryViewModel;

  Future<void> _loadBook() async {
    final homeVm = context.read<HomeViewModel>();
    await homeVm.fetchBookContent(widget.book, preview: widget.isPreview);
    if (!widget.isPreview && mounted && homeVm.bookContent != null) {
      unawaited(_libraryViewModel.fetchLibrary());
      await _restoreReadingPosition(homeVm.savedProgress);
    }
  }

  Future<void> _loadSavedReaderConfig() async {
    final prefs = await ReadingCadenceService.loadReaderPrefs();
    final savedAnnotations = await ReadingCadenceService.loadAnnotations(widget.book.id);
    if (mounted) {
      setState(() {
        _fontSize = prefs.fontSize;
        _lineHeight = prefs.lineHeight;
        _horizontalMargin = prefs.horizontalMargin;
        _themeMode = prefs.themeMode;
        _fontFamily = prefs.fontFamily;
        _annotations = savedAnnotations;
      });
    }
  }

  void _persistReaderConfig() {
    ReadingCadenceService.saveReaderPrefs(
      ReaderDisplayPrefs(
        fontSize: _fontSize,
        lineHeight: _lineHeight,
        horizontalMargin: _horizontalMargin,
        themeMode: _themeMode,
        fontFamily: _fontFamily,
      ),
    );
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
  }

  Future<void> _restoreReadingPosition(double targetPercent) async {
    if (targetPercent <= 0.5) return;

    _isRestoringScroll = true;
    for (int attempt = 0; attempt < 8; attempt++) {
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      if (_scrollController.hasClients) {
        final maxScroll = _scrollController.position.maxScrollExtent;
        if (maxScroll > 100) {
          final targetOffset = (maxScroll * (targetPercent / 100.0)).clamp(0.0, maxScroll);
          await _scrollController.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
          );
          if (mounted) {
            setState(() {
              _currentPercent = targetPercent.clamp(0.0, 100.0);
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Khôi phục tại ${targetPercent.toStringAsFixed(0)}%'),
                backgroundColor: AppColors.darkBlue,
                duration: const Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          break;
        }
      }
    }
    _isRestoringScroll = false;
  }

  void _handleScroll() {
    if (_isRestoringScroll || !_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;
    final current = _scrollController.position.pixels;
    final progress = (current / max).clamp(0.0, 1.0) * 100.0;

    if ((progress - _currentPercent).abs() >= 0.6) {
      setState(() {
        _currentPercent = progress;
      });
    }

    if (widget.isPreview) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        _libraryViewModel.updateProgress(widget.book.id, progress);
      }
    });
  }

  void _flushSaveProgress() {
    if (!_hasRecordedCadence) {
      _hasRecordedCadence = true;
      final elapsed = DateTime.now().difference(_sessionStartTime).inSeconds;
      ReadingCadenceService.recordReadingSeconds(elapsed);
    }
    if (widget.isPreview || _isRestoringScroll) return;
    _debounceTimer?.cancel();
    if (_scrollController.hasClients) {
      final max = _scrollController.position.maxScrollExtent;
      if (max > 0) {
        final current = _scrollController.position.pixels;
        final progress = (current / max).clamp(0.0, 1.0) * 100.0;
        _libraryViewModel.updateProgress(widget.book.id, progress);
      }
    }
  }

  void _scrollByViewport(double factor) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final delta = pos.viewportDimension * factor;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpToPercent(double targetPercent) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final target = (max * (targetPercent / 100.0)).clamp(0.0, max);
    setState(() {
      _currentPercent = targetPercent.clamp(0.0, 100.0);
    });
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  void _scrubToPercent(double percent) {
    setState(() {
      _currentPercent = percent.clamp(0.0, 100.0);
    });
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;
    final target = (max * (percent / 100.0)).clamp(0.0, max);
    _scrollController.jumpTo(target);
  }

  int _estimateRemainingMinutes() {
    final remaining = ((100.0 - _currentPercent).clamp(1.0, 100.0)) / 100.0;
    return (remaining * 45).ceil();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _flushSaveProgress();
    _scrollController.dispose();
    _chatController.dispose();
    _webSelection.dispose();
    super.dispose();
  }

  Color _getBgColor() {
    switch (_themeMode) {
      case 'white':
        return const Color(0xFFFAFBFD); // Trắng xanh dịu mắt
      case 'dark':
        return AppColors.softDark; // #131924 Xanh đen ban đêm
      case 'sepia':
      default:
        return AppColors.editorialSepia; // #F4EFE6 Giấy ngà
    }
  }

  Color _getTextColor() {
    switch (_themeMode) {
      case 'dark':
        return AppColors.darkInk; // #D8E2EF
      case 'white':
        return AppColors.darkBlue; // #16324F
      case 'sepia':
      default:
        return AppColors.sepiaInk; // #2C2623
    }
  }

  String _extractCleanSnippet([String? preferred]) {
    String candidate = (preferred ?? _lastSelectedText).trim();
    if (candidate.isNotEmpty) return candidate;

    final vm = context.read<HomeViewModel>();
    String rawContent = vm.bookContent ?? widget.book.description ?? '';
    rawContent = rawContent
        .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?<\/style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?<\/script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (rawContent.length > 260) {
      return '${rawContent.substring(0, 260).trim()}...';
    }
    return rawContent.isNotEmpty ? rawContent : widget.book.title;
  }

  void _openQuoteCardModal([String? selectedText, String initialColor = 'yellow']) {
    final snippet = _extractCleanSnippet(selectedText);
    final bgColor = _getBgColor();
    final textColor = _getTextColor();
    String selectedColorKey = initialColor;

    final colorOptions = const [
      {'key': 'yellow', 'label': 'Vàng ấm'},
      {'key': 'red', 'label': 'Đỏ hồng'},
      {'key': 'blue', 'label': 'Xanh dương'},
      {'key': 'green', 'label': 'Xanh ngọc'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final accentColor = ReadingCadenceService.highlightDotColor(selectedColorKey);
            final fillHighlightColor = ReadingCadenceService.highlightPaperFillColor(selectedColorKey);

            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'HIGHLIGHT & THẺ TRÍCH DẪN',
                        style: TextStyle(
                          fontFamily: AppColors.monoFont,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: AppColors.brandMain,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Bộ chọn 4 màu Highlight trực tiếp trên trang sách
                  Row(
                    children: [
                      const Text(
                        'Màu tô nổi bật:',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: colorOptions.map((opt) {
                              final key = opt['key']!;
                              final label = opt['label']!;
                              final isSelected = selectedColorKey == key;
                              final dotColor = ReadingCadenceService.highlightDotColor(key);
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  onTap: () => setModalState(() => selectedColorKey = key),
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? dotColor.withValues(alpha: 0.14)
                                          : AppColors.warmPaper,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isSelected ? dotColor : AppColors.hairline,
                                        width: isSelected ? 1.5 : 0.8,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: dotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          label,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                            color: AppColors.darkBlue,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.45),
                        width: 1.1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.only(left: 16),
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: accentColor,
                                width: 3.0,
                              ),
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            decoration: BoxDecoration(
                              color: _themeMode == 'dark'
                                  ? accentColor.withValues(alpha: 0.28)
                                  : fillHighlightColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '“$snippet”',
                              style: TextStyle(
                                fontFamily: AppColors.serifFont,
                                fontSize: 15.5,
                                fontStyle: FontStyle.italic,
                                height: 1.6,
                                color: _themeMode == 'dark' ? textColor : AppColors.inkCharcoal,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Divider(height: 1, thickness: 0.7, color: textColor.withValues(alpha: 0.15)),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.book.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: AppColors.serifFont,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.book.author.toUpperCase(),
                                    style: TextStyle(
                                      fontFamily: AppColors.monoFont,
                                      fontSize: 10,
                                      letterSpacing: 1.2,
                                      color: textColor.withValues(alpha: 0.65),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${ReadingCadenceService.highlightLabel(selectedColorKey).toUpperCase()} • ${_currentPercent.toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontFamily: AppColors.monoFont,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: accentColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(this.context);
                            final updated = await ReadingCadenceService.addAnnotation(
                              widget.book.id,
                              type: 'quote',
                              snippet: snippet,
                              note: 'Highlight (${ReadingCadenceService.highlightLabel(selectedColorKey)})',
                              percent: _currentPercent,
                              colorKey: selectedColorKey,
                            );
                            if (mounted) {
                              setState(() => _annotations = updated);
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Đã tô màu ${ReadingCadenceService.highlightLabel(selectedColorKey)} trong sách & lưu vào Sổ tay!',
                                  ),
                                  backgroundColor: AppColors.darkBlue,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.border_color_rounded, size: 16, color: Colors.white),
                          label: const Text(
                            'Tô màu & Lưu Sổ tay',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          side: const BorderSide(color: AppColors.brandMain, width: 1.1),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(this.context);
                          final formatted =
                              '“$snippet”\n— ${widget.book.title} (${widget.book.author})';
                          await Clipboard.setData(ClipboardData(text: formatted));
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Đã sao chép thẻ trích dẫn vào bộ nhớ tạm.'),
                                backgroundColor: AppColors.darkBlue,
                                behavior: SnackBarBehavior.floating,
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15, color: AppColors.brandMain),
                        label: const Text(
                          'Sao chép',
                          style: TextStyle(
                            color: AppColors.brandMain,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // P0 Dynamic TOC (Tự động bóc tách chương thật từ HTML) + P0/P1 Bookmarks & Sổ tay Highlight Đa màu
  void _openQuickJumpSheet() {
    final rawHtml = context.read<HomeViewModel>().bookContent;
    final chapters = ReadingCadenceService.extractChapters(rawHtml);
    int activeTab = 0; // 0 = Mục lục Chương, 1 = Dấu trang & Sổ tay

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SizedBox(
              height: MediaQuery.of(context).size.height * 0.65,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            _buildSheetTabButton(
                              label: 'MỤC LỤC (${chapters.length})',
                              isActive: activeTab == 0,
                              onTap: () => setSheetState(() => activeTab = 0),
                            ),
                            const SizedBox(width: 10),
                            _buildSheetTabButton(
                              label: 'SỔ TAY & HIGHLIGHT (${_annotations.length})',
                              isActive: activeTab == 1,
                              onTap: () => setSheetState(() => activeTab = 1),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(height: 20, color: AppColors.hairline),
                    if (activeTab == 0)
                      Expanded(
                        child: ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          itemCount: chapters.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            thickness: 0.6,
                            color: AppColors.hairline,
                          ),
                          itemBuilder: (context, idx) {
                            final ch = chapters[idx];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              onTap: () {
                                Navigator.pop(ctx);
                                setState(() {
                                  _previousScrubPercent = _currentPercent;
                                });
                                _jumpToPercent(ch.percent);
                              },
                              title: Text(
                                ch.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppColors.serifFont,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.darkBlue,
                                ),
                              ),
                              trailing: Text(
                                '${ch.percent.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontFamily: AppColors.monoFont,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brandMain,
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    else
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.brandMain,
                                side: const BorderSide(color: AppColors.brandMain),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              onPressed: () async {
                                final updated = await ReadingCadenceService.addAnnotation(
                                  widget.book.id,
                                  type: 'bookmark',
                                  snippet: 'Dấu trang tại vị trí ${_currentPercent.toStringAsFixed(0)}%',
                                  note: 'Đánh dấu nhanh',
                                  percent: _currentPercent,
                                );
                                setState(() => _annotations = updated);
                                setSheetState(() {});
                              },
                              icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                              label: Text(
                                'Đánh dấu vị trí hiện tại (${_currentPercent.toStringAsFixed(0)}%)',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: _annotations.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'Chưa có dấu trang hoặc đoạn Highlight nào.\nHãy bôi đen văn bản trong sách để chọn màu Highlight (Vàng / Đỏ / Xanh).',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: AppColors.textHint, fontSize: 13),
                                      ),
                                    )
                                  : ListView.separated(
                                      physics: const BouncingScrollPhysics(),
                                      itemCount: _annotations.length,
                                      separatorBuilder: (_, _) => const Divider(
                                        height: 16,
                                        color: AppColors.hairline,
                                      ),
                                      itemBuilder: (context, idx) {
                                        final item = _annotations[idx];
                                        final isBookmark = item.type == 'bookmark';
                                        final dotColor = isBookmark
                                            ? AppColors.brandMain
                                            : ReadingCadenceService.highlightDotColor(item.colorKey);
                                        final fillColor = isBookmark
                                            ? AppColors.lightBlue
                                            : ReadingCadenceService.highlightPaperFillColor(item.colorKey);

                                        return InkWell(
                                          onTap: () {
                                            Navigator.pop(ctx);
                                            setState(() {
                                              _previousScrubPercent = _currentPercent;
                                            });
                                            _jumpToPercent(item.percent);
                                          },
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(top: 3),
                                                child: Icon(
                                                  isBookmark
                                                      ? Icons.bookmark_rounded
                                                      : Icons.border_color_rounded,
                                                  size: 17,
                                                  color: dotColor,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: fillColor,
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border(
                                                          left: BorderSide(color: dotColor, width: 2.5),
                                                        ),
                                                      ),
                                                      child: Text(
                                                        item.snippet,
                                                        maxLines: 2,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontFamily: AppColors.serifFont,
                                                          fontSize: 13.5,
                                                          fontStyle: isBookmark
                                                              ? FontStyle.normal
                                                              : FontStyle.italic,
                                                          fontWeight: isBookmark
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          color: AppColors.inkCharcoal,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Row(
                                                      children: [
                                                        Text(
                                                          'Vị trí ${item.percent.toStringAsFixed(0)}% • ${item.createdAt}',
                                                          style: const TextStyle(
                                                            fontFamily: AppColors.monoFont,
                                                            fontSize: 10.5,
                                                            color: AppColors.textHint,
                                                          ),
                                                        ),
                                                        if (!isBookmark) ...[
                                                          const Spacer(),
                                                          for (final ck in ['yellow', 'red', 'blue', 'green'])
                                                            GestureDetector(
                                                              onTap: () async {
                                                                final updated = await ReadingCadenceService
                                                                    .updateAnnotationColor(
                                                                  widget.book.id,
                                                                  item.id,
                                                                  ck,
                                                                );
                                                                setState(() => _annotations = updated);
                                                                setSheetState(() {});
                                                              },
                                                              child: Container(
                                                                margin: const EdgeInsets.only(left: 6),
                                                                width: 14,
                                                                height: 14,
                                                                decoration: BoxDecoration(
                                                                  color: ReadingCadenceService
                                                                      .highlightDotColor(ck),
                                                                  shape: BoxShape.circle,
                                                                  border: Border.all(
                                                                    color: item.colorKey == ck
                                                                        ? AppColors.inkCharcoal
                                                                        : Colors.transparent,
                                                                    width: 1.5,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                        ],
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 17,
                                                  color: AppColors.textHint,
                                                ),
                                                onPressed: () async {
                                                  final updated =
                                                      await ReadingCadenceService.removeAnnotation(
                                                    widget.book.id,
                                                    item.id,
                                                  );
                                                  setState(() => _annotations = updated);
                                                  setSheetState(() {});
                                                },
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSheetTabButton({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? AppColors.brandMain : AppColors.lightBlue,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppColors.monoFont,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: isActive ? Colors.white : AppColors.darkBlue,
          ),
        ),
      ),
    );
  }

  // P1: Tìm kiếm từ khóa nội văn bản (In-book Search)
  void _openInBookSearchModal() {
    final rawHtml = context.read<HomeViewModel>().bookContent;
    final searchCtrl = TextEditingController();
    List<InBookSearchResult> results = [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.58,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'TÌM KIẾM TRONG ẤN PHẨM',
                            style: TextStyle(
                              fontFamily: AppColors.monoFont,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              color: AppColors.brandMain,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        style: const TextStyle(fontSize: 14, color: AppColors.darkBlue),
                        decoration: InputDecoration(
                          hintText: 'Nhập từ khóa hoặc tên nhân vật...',
                          hintStyle: const TextStyle(fontSize: 13, color: AppColors.textHint),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.brandMain),
                          filled: true,
                          fillColor: AppColors.lightBlue,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: const BorderSide(color: AppColors.hairline),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: const BorderSide(color: AppColors.hairline),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: const BorderSide(color: AppColors.brandMain, width: 1.4),
                          ),
                        ),
                        onChanged: (val) {
                          setModalState(() {
                            results = ReadingCadenceService.searchInBook(rawHtml, val);
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: searchCtrl.text.trim().length < 2
                            ? const Center(
                                child: Text(
                                  'Nhập tối thiểu 2 ký tự để tra cứu nội dung trong sách.',
                                  style: TextStyle(color: AppColors.textHint, fontSize: 13),
                                ),
                              )
                            : results.isEmpty
                                ? const Center(
                                    child: Text(
                                      'Không tìm thấy đoạn văn nào khớp với từ khóa.',
                                      style: TextStyle(color: AppColors.textHint, fontSize: 13),
                                    ),
                                  )
                                : ListView.separated(
                                    physics: const BouncingScrollPhysics(),
                                    itemCount: results.length,
                                    separatorBuilder: (_, _) => const Divider(
                                      height: 16,
                                      color: AppColors.hairline,
                                    ),
                                    itemBuilder: (context, idx) {
                                      final item = results[idx];
                                      return InkWell(
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          setState(() {
                                            _previousScrubPercent = _currentPercent;
                                          });
                                          _jumpToPercent(item.percent);
                                        },
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.snippet,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontFamily: AppColors.serifFont,
                                                  fontSize: 13.5,
                                                  color: AppColors.darkBlue,
                                                  height: 1.45,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Text(
                                              '${item.percent.toStringAsFixed(0)}%',
                                              style: const TextStyle(
                                                fontFamily: AppColors.monoFont,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.brandMain,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openReaderSettingsModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TÙY CHỈNH TRANG ĐỌC',
                      style: TextStyle(
                        fontFamily: AppColors.monoFont,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5,
                        color: AppColors.brandMain,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'PHÔNG CHỮ (TYPOGRAPHY)',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    letterSpacing: 1.2,
                    color: AppColors.textHint,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildOptionChip(
                        label: 'Georgia (Serif có chân)',
                        isSelected: _fontFamily == 'Georgia',
                        onTap: () {
                          setModalState(() => _fontFamily = 'Georgia');
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOptionChip(
                        label: 'Sans-serif (Không chân)',
                        isSelected: _fontFamily == 'sans-serif',
                        onTap: () {
                          setModalState(() => _fontFamily = 'sans-serif');
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'CỠ CHỮ HIỂN THỊ',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    letterSpacing: 1.2,
                    color: AppColors.textHint,
                  ),
                ),
                Row(
                  children: [
                    const Text(
                      'A',
                      style: TextStyle(
                        fontFamily: AppColors.serifFont,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _fontSize,
                        min: 14.0,
                        max: 24.0,
                        divisions: 10,
                        activeColor: AppColors.brandMain,
                        inactiveColor: AppColors.hairline,
                        onChanged: (val) {
                          setModalState(() => _fontSize = val);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const Text(
                      'A',
                      style: TextStyle(
                        fontFamily: AppColors.serifFont,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'CHIỀU CAO DÒNG (LINE HEIGHT)',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    letterSpacing: 1.2,
                    color: AppColors.textHint,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildOptionChip(
                        label: '1.5x',
                        isSelected: (_lineHeight - 1.5).abs() < 0.05,
                        onTap: () {
                          setModalState(() => _lineHeight = 1.5);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOptionChip(
                        label: '1.65x (Chuẩn)',
                        isSelected: (_lineHeight - 1.65).abs() < 0.05,
                        onTap: () {
                          setModalState(() => _lineHeight = 1.65);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOptionChip(
                        label: '1.85x',
                        isSelected: (_lineHeight - 1.85).abs() < 0.05,
                        onTap: () {
                          setModalState(() => _lineHeight = 1.85);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'LỀ TRANG NGANG (MARGINS 20PX – 32PX)',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    letterSpacing: 1.2,
                    color: AppColors.textHint,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildOptionChip(
                        label: '20px',
                        isSelected: (_horizontalMargin - 20.0).abs() < 1.0,
                        onTap: () {
                          setModalState(() => _horizontalMargin = 20.0);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOptionChip(
                        label: '24px (Chuẩn)',
                        isSelected: (_horizontalMargin - 24.0).abs() < 1.0,
                        onTap: () {
                          setModalState(() => _horizontalMargin = 24.0);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOptionChip(
                        label: '32px',
                        isSelected: (_horizontalMargin - 32.0).abs() < 1.0,
                        onTap: () {
                          setModalState(() => _horizontalMargin = 32.0);
                          setState(() {});
                          _persistReaderConfig();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'CHẾ ĐỘ NỀN GIẤY',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                    letterSpacing: 1.2,
                    color: AppColors.textHint,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildThemeOption(
                        'white',
                        'Sáng dịu',
                        const Color(0xFFFAFBFD),
                        AppColors.darkBlue,
                        setModalState,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildThemeOption(
                        'sepia',
                        'Giấy ngà',
                        AppColors.editorialSepia,
                        AppColors.sepiaInk,
                        setModalState,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildThemeOption(
                        'dark',
                        'Xanh đêm',
                        AppColors.softDark,
                        AppColors.darkInk,
                        setModalState,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOptionChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.brandMain : AppColors.lightBlue,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? AppColors.brandMain : AppColors.hairline,
            width: 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppColors.monoFont,
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : AppColors.darkBlue,
          ),
        ),
      ),
    );
  }

  Widget _buildThemeOption(
    String mode,
    String label,
    Color bg,
    Color text,
    void Function(void Function()) setModalState,
  ) {
    final isSelected = _themeMode == mode;
    return GestureDetector(
      onTap: () {
        setModalState(() => _themeMode = mode);
        setState(() {});
        _persistReaderConfig();
      },
      child: Column(
        children: [
          Container(
            height: 42,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isSelected ? AppColors.brandMain : AppColors.hairline,
                width: isSelected ? 2.0 : 1.0,
              ),
            ),
            child: Center(
              child: Text(
                'Aa',
                style: TextStyle(
                  fontFamily: AppColors.serifFont,
                  color: text,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? AppColors.brandMain : AppColors.textHint,
            ),
          ),
        ],
      ),
    );
  }

  void _handleAiQuickAction(String action, String selectedText) {
    final viewModel = context.read<HomeViewModel>();
    if (viewModel.isAiProcessing) return;
    String targetText = selectedText.trim();
    if (targetText.isEmpty) return;
    if (targetText.length > 2000) {
      targetText = targetText.substring(0, 2000);
    }

    unawaited(viewModel.processAiQuickAction(action: action, selectedText: targetText));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (context) {
        return Consumer<HomeViewModel>(
          builder: (context, vm, child) {
            return Container(
              padding: const EdgeInsets.all(24),
              height: MediaQuery.of(context).size.height * 0.44,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    action == 'explain'
                        ? 'Giải thích ngữ cảnh'
                        : action == 'summarize'
                            ? 'Tóm tắt nội dung'
                            : 'Bản dịch',
                    style: const TextStyle(
                      fontFamily: AppColors.serifFont,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.darkBlue,
                    ),
                  ),
                  const Divider(height: 24, color: AppColors.hairline),
                  Expanded(
                    child: vm.isAiProcessing
                        ? const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircularProgressIndicator(
                                  color: AppColors.brandMain,
                                  strokeWidth: 2,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Đang phân tích văn bản...',
                                  style: TextStyle(color: AppColors.textHint, fontSize: 13),
                                ),
                              ],
                            ),
                          )
                        : SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Text(
                              vm.aiResponse ?? 'Không có phản hồi.',
                              style: const TextStyle(
                                fontFamily: AppColors.serifFont,
                                fontSize: 15.5,
                                height: 1.65,
                                color: AppColors.darkBlue,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sendQuestionToAi(
    String text,
    void Function(void Function()) setBottomSheetState,
  ) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    setBottomSheetState(() {
      _chatMessages.add({'role': 'user', 'content': trimmed});
      _chatController.clear();
    });

    final aiReply = await context.read<HomeViewModel>().askAiAboutBook(
          bookId: widget.book.id,
          question: trimmed,
        );

    if (mounted) {
      setBottomSheetState(() {
        _chatMessages.add({'role': 'ai', 'content': aiReply});
      });
    }
  }

  void _openAiChatAssistant() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setBottomSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.65,
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Trợ lý đọc sách AI',
                                style: TextStyle(
                                  fontFamily: AppColors.serifFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                  color: AppColors.darkBlue,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textHint),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const Divider(height: 20, color: AppColors.hairline),
                    Expanded(
                      child: _chatMessages.isEmpty
                          ? SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 6),
                                  const Text(
                                    'GỢI Ý TRA CỨU NHANH',
                                    style: TextStyle(
                                      fontFamily: AppColors.monoFont,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.4,
                                      color: AppColors.brandMain,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ..._suggestedPrompts.map(
                                    (prompt) => Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: InkWell(
                                        onTap: () => _sendQuestionToAi(prompt, setBottomSheetState),
                                        borderRadius: BorderRadius.circular(6),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.lightBlue,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: AppColors.hairline),
                                          ),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  prompt,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.darkBlue,
                                                  ),
                                                ),
                                              ),
                                              const Icon(
                                                Icons.north_east_rounded,
                                                size: 15,
                                                color: AppColors.brandMain,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount: _chatMessages.length,
                              itemBuilder: (context, index) {
                                final msg = _chatMessages[index];
                                final isUser = msg['role'] == 'user';
                                return Align(
                                  alignment: isUser
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isUser
                                          ? AppColors.brandMain
                                          : AppColors.lightBlue,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      msg['content'] ?? '',
                                      style: TextStyle(
                                        color: isUser ? Colors.white : AppColors.darkBlue,
                                        fontSize: 14,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _chatController,
                            decoration: InputDecoration(
                              hintText: 'Nhập câu hỏi về tác phẩm...',
                              hintStyle: const TextStyle(fontSize: 13.5, color: AppColors.textHint),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                                borderSide: const BorderSide(color: AppColors.hairline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                                borderSide: const BorderSide(color: AppColors.brandMain, width: 1.5),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                            ),
                            onSubmitted: (val) => _sendQuestionToAi(val, setBottomSheetState),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.send_rounded, color: AppColors.brandMain),
                          onPressed: () => _sendQuestionToAi(
                            _chatController.text,
                            setBottomSheetState,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _buildPreviewHtml(HomeViewModel vm) {
    final full = vm.bookContent;
    if (full != null && full.trim().isNotEmpty && !vm.isPaywall) {
      if (full.length > 9000) {
        return '${full.substring(0, 9000)}<p><em>[...]</em></p>';
      }
      return full;
    }
    final desc = (widget.book.description ?? '')
        .replaceAll('📖', '')
        .replaceAll('ℹ️', '')
        .replaceAll('\n', '<br/>');
    return '''
      <h3>Trích đoạn giới thiệu</h3>
      <p>$desc</p>
      <hr/>
      <p><em>Bạn đang xem bản đọc thử của ấn phẩm <strong>${widget.book.title}</strong> (${widget.book.author}). Vui lòng mở khóa bản quyền để đọc toàn văn tác phẩm.</em></p>
    ''';
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<HomeViewModel>();
    final bgColor = _getBgColor();
    final textColor = _getTextColor();
    final sideMargin = ((MediaQuery.sizeOf(context).width - 720) / 2)
        .clamp(_horizontalMargin, double.infinity)
        .toDouble();

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        _flushSaveProgress();
      },
      child: Scaffold(
        backgroundColor: bgColor,
        // Thanh AppBar luôn hiển thị nút Quay lại, Tên sách và các nút tương tác nhanh
        appBar: _showControls
            ? AppBar(
                backgroundColor: bgColor,
                elevation: 0,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: textColor),
                  tooltip: 'Quay lại',
                  onPressed: () {
                    _flushSaveProgress();
                    Navigator.pop(context);
                  },
                ),
                title: Text(
                  widget.isPreview ? 'Đọc thử • ${widget.book.title}' : widget.book.title,
                  style: TextStyle(
                    fontFamily: AppColors.serifFont,
                    color: textColor,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                actions: [
                  IconButton(
                    icon: Icon(Icons.search_rounded, size: 21, color: textColor),
                    tooltip: 'Tìm trong sách',
                    onPressed: _openInBookSearchModal,
                  ),
                  const SizedBox(width: 4),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(
                    height: 1,
                    thickness: 0.7,
                    color: textColor.withValues(alpha: 0.12),
                  ),
                ),
              )
            : null,
        body: SafeArea(
          child: viewModel.isLoadingContent
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(
                        color: AppColors.brandMain,
                        strokeWidth: 2,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Đang tải ấn phẩm...',
                        style: TextStyle(
                          fontFamily: AppColors.serifFont,
                          color: textColor.withValues(alpha: 0.7),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                )
              : (!widget.isPreview && viewModel.isPaywall)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.lock_outline_rounded, size: 46, color: AppColors.brandMain),
                            const SizedBox(height: 16),
                            Text(
                              widget.book.title,
                              style: TextStyle(
                                fontFamily: AppColors.serifFont,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Ấn phẩm yêu cầu bản quyền để đọc toàn văn.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: textColor.withValues(alpha: 0.65), fontSize: 14),
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.brandMain,
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                elevation: 0,
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: const Text(
                                'Quay lại mở khóa',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : (!widget.isPreview && viewModel.contentError != null)
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  viewModel.contentError!,
                                  style: TextStyle(color: textColor),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                OutlinedButton(
                                  onPressed: _loadBook,
                                  child: const Text('Thử lại'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : SelectionArea(
                          onSelectionChanged: (content) {
                            _lastSelectedText = content?.plainText.trim() ?? '';
                            if (kIsWeb) _webSelection.value = _lastSelectedText;
                          },
                          contextMenuBuilder: (context, selectableRegionState) {
                            return AdaptiveTextSelectionToolbar.buttonItems(
                              anchors: selectableRegionState.contextMenuAnchors,
                              buttonItems: [
                                ContextMenuButtonItem(
                                  onPressed: () {
                                    final txt = _lastSelectedText;
                                    selectableRegionState.hideToolbar();
                                    _openQuoteCardModal(txt);
                                  },
                                  label: 'Tô màu / Trích dẫn',
                                ),
                                ContextMenuButtonItem(
                                  onPressed: () {
                                    final txt = _lastSelectedText;
                                    selectableRegionState.hideToolbar();
                                    _handleAiQuickAction('explain', txt);
                                  },
                                  label: 'Giải thích',
                                ),
                                ContextMenuButtonItem(
                                  onPressed: () {
                                    final txt = _lastSelectedText;
                                    selectableRegionState.hideToolbar();
                                    _handleAiQuickAction('summarize', txt);
                                  },
                                  label: 'Tóm tắt',
                                ),
                                ContextMenuButtonItem(
                                  onPressed: () {
                                    final txt = _lastSelectedText;
                                    selectableRegionState.hideToolbar();
                                    _handleAiQuickAction('translate', txt);
                                  },
                                  label: 'Dịch',
                                ),
                              ],
                            );
                          },
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              sideMargin,
                              20,
                              sideMargin,
                              56,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Trang bìa mở đầu (Frontispiece)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 36, top: 8),
                                  padding: const EdgeInsets.only(bottom: 32),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: textColor.withValues(alpha: 0.15),
                                        width: 0.8,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      if (widget.book.coverUrl != null && widget.book.coverUrl!.isNotEmpty)
                                        AtmosphericBookCover(
                                          coverUrl: widget.book.coverUrl,
                                          width: 140,
                                          height: 210,
                                          highElevation: true,
                                        ),
                                      const SizedBox(height: 24),
                                      Text(
                                        widget.book.title,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: AppColors.serifFont,
                                          fontSize: _fontSize + 6,
                                          fontWeight: FontWeight.w700,
                                          color: textColor,
                                          height: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        widget.book.author.toUpperCase(),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: AppColors.monoFont,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 1.6,
                                          color: textColor.withValues(alpha: 0.6),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                HtmlWidget(
                                  _renderedHtml(
                                    widget.isPreview
                                        ? _buildPreviewHtml(viewModel)
                                        : (viewModel.bookContent ?? '<p>Nội dung trống.</p>'),
                                  ),
                                  factoryBuilder: kIsWeb ? _ReaderWidgetFactory.new : null,
                                  textStyle: TextStyle(
                                    fontFamily: _fontFamily == 'sans-serif' ? null : AppColors.serifFont,
                                    fontSize: _fontSize,
                                    height: _lineHeight,
                                    color: textColor,
                                  ),
                                ),
                                if (widget.isPreview) ...[
                                  const SizedBox(height: 36),
                                  Container(
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppColors.brandMain.withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          'Hết phần đọc thử',
                                          style: TextStyle(
                                            fontFamily: AppColors.serifFont,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Mở khóa bản quyền để đọc toàn văn tác phẩm.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: textColor.withValues(alpha: 0.7),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.brandMain,
                                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            elevation: 0,
                                          ),
                                          onPressed: () => Navigator.pop(context),
                                          child: const Text(
                                            'Mở khóa toàn văn',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
        ),
        // Thanh điều khiển dưới đáy luôn có nút tương tác rõ ràng
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kIsWeb) _buildWebSelectionActions(bgColor, textColor),
            _showControls
                ? _buildThumbZoneBottomPanel(bgColor, textColor)
                : _buildDistractionFreeFooter(bgColor, textColor),
          ],
        ),
      ),
    );
  }

  Widget _buildWebSelectionActions(Color background, Color foreground) {
    return ValueListenableBuilder<String>(
      valueListenable: _webSelection,
      builder: (context, selection, actions) {
        if (selection.isEmpty) return const SizedBox.shrink();
        return TapRegion(
          // Keep the selection alive until the action receives the click.
          groupId: SelectableRegion,
          child: actions!,
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: background,
          border: Border(top: BorderSide(color: foreground.withValues(alpha: .16))),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (action, label) in const [
              ('explain', 'Giải thích'),
              ('summarize', 'Tóm tắt'),
              ('translate', 'Dịch'),
            ])
              TextButton(
                onPressed: () {
                  final selection = _webSelection.value;
                  _webSelection.value = '';
                  _handleAiQuickAction(action, selection);
                },
                child: Text(label),
              ),
            IconButton(
              tooltip: 'Ẩn công cụ cho đoạn đã chọn',
              onPressed: () => _webSelection.value = '',
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  // Chân trang khi thu gọn: Vẫn có nút "< Quay lại" và nút "Mở công cụ" rõ ràng để không bao giờ bị kẹt
  Widget _buildDistractionFreeFooter(Color bgColor, Color textColor) {
    final remainingMins = _estimateRemainingMinutes();
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(color: textColor.withValues(alpha: 0.12), width: 0.7),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: () {
                _flushSaveProgress();
                Navigator.pop(context);
              },
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.arrow_back_ios_new_rounded, size: 13, color: textColor.withValues(alpha: 0.65)),
                    const SizedBox(width: 4),
                    Text(
                      'Quay lại',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textColor.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              '${_currentPercent.toStringAsFixed(0)}% • ~$remainingMins phút',
              style: TextStyle(
                fontFamily: AppColors.monoFont,
                fontSize: 11,
                color: textColor.withValues(alpha: 0.55),
              ),
            ),
            InkWell(
              onTap: _toggleControls,
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.brandMain.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Hiện công cụ',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brandMain,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Bảng điều khiển dưới đáy chuẩn Thumb-Zone Ergonomics + Smart Scrubber
  Widget _buildThumbZoneBottomPanel(Color bgColor, Color textColor) {
    final accent = ThemeData.estimateBrightnessForColor(bgColor) == Brightness.dark
        ? const Color(0xFFACD9BC)
        : AppColors.brandMain;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(color: textColor.withValues(alpha: 0.14), width: 0.8),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_previousScrubPercent != null &&
                (_previousScrubPercent! - _currentPercent).abs() >= 2.0)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () {
                    final target = _previousScrubPercent!;
                    setState(() {
                      _previousScrubPercent = null;
                    });
                    _jumpToPercent(target);
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      border: Border.all(color: accent.withValues(alpha: 0.4)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Quay lại vị trí ${_previousScrubPercent!.toStringAsFixed(0)}% ↩',
                      style: TextStyle(
                        fontFamily: AppColors.monoFont,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ),

            // Thanh trượt tiến độ + Nút lùi/tiến trang nhanh
            Row(
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left_rounded, color: textColor, size: 22),
                  tooltip: 'Trang trước',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _scrollByViewport(-0.82),
                ),
                Text(
                  '${_currentPercent.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2.5,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: accent,
                      inactiveTrackColor: textColor.withValues(alpha: 0.15),
                      thumbColor: accent,
                    ),
                    child: Slider(
                      value: _currentPercent.clamp(0.0, 100.0),
                      min: 0.0,
                      max: 100.0,
                      onChangeStart: (val) {
                        _previousScrubPercent ??= val;
                      },
                      onChanged: _scrubToPercent,
                      onChangeEnd: (_) => _flushSaveProgress(),
                    ),
                  ),
                ),
                Text(
                  '~${_estimateRemainingMinutes()}p',
                  style: TextStyle(
                    fontFamily: AppColors.monoFont,
                    fontSize: 11,
                    color: textColor.withValues(alpha: 0.6),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.chevron_right_rounded, color: textColor, size: 22),
                  tooltip: 'Trang tiếp',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _scrollByViewport(0.82),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Hàng 5 nút công cụ tương tác dưới ngón cái
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildThumbAction(
                  icon: Icons.toc_rounded,
                  label: 'Mục lục',
                  textColor: textColor,
                  onTap: _openQuickJumpSheet,
                ),
                _buildThumbAction(
                  icon: Icons.text_fields_rounded,
                  label: 'Hiển thị',
                  textColor: textColor,
                  onTap: _openReaderSettingsModal,
                ),
                _buildThumbAction(
                  icon: Icons.format_quote_rounded,
                  label: 'Trích dẫn',
                  textColor: textColor,
                  onTap: () => _openQuoteCardModal(),
                ),
                _buildThumbAction(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Trợ lý AI',
                  textColor: accent,
                  onTap: _openAiChatAssistant,
                ),
                _buildThumbAction(
                  icon: Icons.fullscreen_rounded,
                  label: 'Thu gọn',
                  textColor: textColor,
                  onTap: _toggleControls,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbAction({
    required IconData icon,
    required String label,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: textColor,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _ReaderWidgetFactory extends WidgetFactory {
  static final _navigationTable = BuildOp.v2(
    onRenderBlock: (_, placeholder) => placeholder.wrapWith(
      (_, child) => SelectionContainer.disabled(child: child),
    ),
  );

  @override
  void parse(BuildTree tree) {
    super.parse(tree);
    if (tree.element.localName != 'table') return;

    final cells = tree.element.querySelectorAll('td, th');
    // Offscreen navigation tables can leak their cell text into web selections.
    if (cells.isNotEmpty && cells.every((cell) {
      final link = cell.querySelector('a[href^="#"]');
      return link != null && link.text.trim() == cell.text.trim();
    })) {
      tree.register(_navigationTable);
    }
  }
}
