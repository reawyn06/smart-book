import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/datasources/offline_reading_store.dart';
import '../../domain/models/book.dart';
import '../viewmodels/home_view_model.dart';
import '../viewmodels/library_view_model.dart';
import '../widgets/book_cover_widget.dart';
import 'reader_screen.dart';

class BookDetailScreen extends StatefulWidget {
  final Book book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  late bool _isPurchased;
  bool _isCreatingOrder = false;
  final DioClient _dioClient = DioClient();
  bool _checkingOffline = true;
  bool _downloadingOffline = false;
  bool _savedOffline = false;

  bool get _canSaveOffline => widget.book.isFree && OfflineReadingStore.supported;

  @override
  void initState() {
    super.initState();
    _isPurchased = widget.book.isPurchased ||
        context.read<HomeViewModel>().ownsBook(widget.book.id);
    _checkPurchasedStatus();
    if (_canSaveOffline) _loadOfflineStatus();
  }

  Future<void> _loadOfflineStatus() async {
    try {
      _savedOffline = await OfflineReadingStore.instance.isSaved(widget.book.id);
    } catch (_) {
      // An unavailable local database should leave the download action retryable.
    } finally {
      if (mounted) setState(() => _checkingOffline = false);
    }
  }

  Future<void> _saveOffline() async {
    if (_downloadingOffline || _savedOffline) return;
    setState(() => _downloadingOffline = true);
    try {
      await context.read<HomeViewModel>().downloadForOffline(widget.book);
      if (!mounted) return;
      setState(() => _savedOffline = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu trong Tủ sách → Sách đọc offline.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được sách. Hãy kiểm tra kết nối rồi thử lại.')),
      );
    } finally {
      if (mounted) setState(() => _downloadingOffline = false);
    }
  }

  Widget _buildOfflineButton() {
    final waiting = _checkingOffline || _downloadingOffline;
    return OutlinedButton.icon(
      onPressed: waiting || _savedOffline ? null : _saveOffline,
      style: _savedOffline
          ? OutlinedButton.styleFrom(
              disabledForegroundColor: AppTheme.colorsOf(context).textMain,
            )
          : null,
      icon: waiting
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(_savedOffline ? Icons.check_rounded : Icons.download_outlined),
      label: Text(
        _downloadingOffline
            ? 'Đang lưu…'
            : _savedOffline
                ? 'Đã lưu offline'
                : 'Lưu để đọc offline',
      ),
    );
  }

  Future<void> _checkPurchasedStatus() async {
    if (widget.book.isFree || _isPurchased) return;
    final home = context.read<HomeViewModel>();
    await home.refreshPurchases();
    if (mounted && home.ownsBook(widget.book.id)) {
      setState(() => _isPurchased = true);
    }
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

  Future<void> _handleBookAction() async {
    HapticFeedback.lightImpact();
    if (widget.book.isFree || _isPurchased) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReaderScreen(book: widget.book),
        ),
      );
      return;
    }

    await _createAndOpenOrder('MOCK');
  }

  Future<void> _createAndOpenOrder(String method) async {
    setState(() {
      _isCreatingOrder = true;
    });

    try {
      final orderRes = await _dioClient.dio.post(
        '/payments/orders',
        data: {
          'book_id': widget.book.id,
          'payment_method': method,
        },
      );

      final orderData = orderRes.data;
      final orderId = orderData['id']?.toString() ?? '';
      final orderCode = orderData['order_code']?.toString() ?? '';
      final amount = orderData['amount'] ?? widget.book.price;

      if (!mounted) return;

      _showCheckoutModal(
        orderId: orderId,
        orderCode: orderCode,
        amount: amount,
        initialMethod: method,
      );
    } catch (e) {
      if (!mounted) return;
      String errorMsg = e.toString();
      if (e is DioException && e.response?.data != null) {
        final data = e.response!.data;
        if (data is Map && data.containsKey('detail')) {
          errorMsg = data['detail'].toString();
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tạo đơn hàng: $errorMsg'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCreatingOrder = false;
        });
      }
    }
  }

  void _showCheckoutModal({
    required String orderId,
    required String orderCode,
    required dynamic amount,
    required String initialMethod,
  }) {
    final colors = AppTheme.colorsOf(context);
    bool isProcessing = false;
    String selectedMethod = initialMethod;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final libVm = context.read<LibraryViewModel>();
    final homeVm = context.read<HomeViewModel>();
    final shortCode = orderCode.isNotEmpty
        ? orderCode
        : (orderId.length > 8 ? orderId.substring(0, 8).toUpperCase() : orderId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (dlgCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              20,
              24,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'THANH TOÁN BẢN QUYỀN',
                    style: TextStyle(
                      fontFamily: AppColors.monoFont,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Xác nhận giao dịch',
                    style: TextStyle(
                      fontFamily: AppColors.serifFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 21,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bảo mật chữ ký số HMAC-SHA256 & Idempotency',
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                  Divider(height: 28, color: colors.border),
                  Text(
                    'PHƯƠNG THỨC',
                    style: TextStyle(
                      fontFamily: AppColors.monoFont,
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                      letterSpacing: 1.2,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Phương thức VietQR Napas247 đang được cập nhật.'),
                                duration: Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: colors.border),
                            ),
                            child: Center(
                              child: Text(
                                'VietQR Napas247',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () => setDialogState(() => selectedMethod = 'MOCK'),
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                            decoration: BoxDecoration(
                              color: selectedMethod == 'MOCK'
                                  ? (colors.isDark ? colors.accent : AppColors.inkCharcoal)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: selectedMethod == 'MOCK'
                                    ? (colors.isDark ? colors.accent : AppColors.inkCharcoal)
                                    : colors.border,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                'Ví điện tử 1-Chạm',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                  color: selectedMethod == 'MOCK'
                                      ? Colors.white
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.isDark
                          ? colors.cardBackground
                          : AppColors.editorialSepia.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: colors.border, width: 0.8),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Ấn phẩm', style: TextStyle(color: colors.textSecondary, fontSize: 13)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                widget.book.title,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppColors.serifFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Mã giao dịch', style: TextStyle(color: colors.textSecondary, fontSize: 13)),
                            Text(
                              '#$shortCode',
                              style: TextStyle(
                                fontFamily: AppColors.monoFont,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Divider(height: 20, color: colors.border),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Tổng thanh toán',
                              style: TextStyle(fontWeight: FontWeight.w600, color: colors.textPrimary),
                            ),
                            Text(
                              _formatPrice(widget.book.price),
                              style: TextStyle(
                                fontFamily: AppColors.monoFont,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: colors.isDark ? colors.accent : AppColors.inkCharcoal,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            side: BorderSide(color: colors.border),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          ),
                          onPressed: isProcessing
                              ? null
                              : () async {
                                  try {
                                    await _dioClient.dio.post('/payments/orders/$orderId/cancel');
                                  } catch (_) {}
                                  if (dlgCtx.mounted) Navigator.pop(dlgCtx);
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Đã hủy giao dịch.'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                          child: Text(
                            'Hủy',
                            style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.isDark ? colors.accent : AppColors.inkCharcoal,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                            elevation: 0,
                          ),
                          onPressed: isProcessing
                              ? null
                              : () async {
                                  setDialogState(() {
                                    isProcessing = true;
                                  });

                                  try {
                                    await _dioClient.dio.post(
                                      '/payments/mock-checkout/$orderId?action=SUCCESS',
                                    );

                                    final statusRes = await _dioClient.dio.get(
                                      '/payments/orders/$orderId/status',
                                    );

                                    if (statusRes.data['has_purchased'] == true ||
                                        statusRes.data['status'] == 'COMPLETED') {
                                      if (!mounted) return;
                                      setState(() {
                                        _isPurchased = true;
                                      });
                                      homeVm.markPurchased(widget.book.id);

                                      try {
                                        libVm.fetchLibrary();
                                      } catch (_) {}

                                      if (dlgCtx.mounted) Navigator.pop(dlgCtx);

                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text('Thanh toán hoàn tất. Đã mở khóa ấn phẩm.'),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );

                                      nav.push(
                                        MaterialPageRoute(
                                          builder: (_) => ReaderScreen(book: widget.book),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    setDialogState(() {
                                      isProcessing = false;
                                    });
                                    String errorMsg = e.toString();
                                    if (e is DioException && e.response?.data != null) {
                                      final data = e.response!.data;
                                      if (data is Map && data.containsKey('detail')) {
                                        errorMsg = data['detail'].toString();
                                      }
                                    }
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('Giao dịch thất bại: $errorMsg'),
                                        backgroundColor: Colors.red.shade700,
                                      ),
                                    );
                                  }
                                },
                          child: isProcessing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white),
                                )
                              : Text(
                                  'Xác nhận thanh toán',
                                  style: TextStyle(
                                    color: colors.isDark ? Colors.white : AppColors.warmPaper,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final hasCover = widget.book.coverUrl != null && widget.book.coverUrl!.isNotEmpty;
    final cleanDescription = (widget.book.description != null && widget.book.description!.trim().isNotEmpty)
        ? widget.book.description!
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .trim()
        : 'Chưa có thông tin giới thiệu cho ấn phẩm này.';

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: colors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          Consumer<LibraryViewModel>(
            builder: (context, libVm, _) {
              final isFav = libVm.items.any(
                (e) => e.bookId == widget.book.id && e.isFavorite,
              );
              return IconButton(
                icon: Icon(
                  isFav ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  size: 21,
                  color: isFav ? colors.accent : colors.textPrimary,
                ),
                onPressed: () async {
                  await libVm.toggleFavorite(widget.book.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isFav
                              ? 'Đã bỏ đánh dấu khỏi tủ sách.'
                              : 'Đã lưu vào danh mục đánh dấu.',
                        ),
                        duration: const Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Trưng bày bìa sách (80% Editorial + 15% Atmospheric Ambient Backdrop)
            Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 30),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors.isDark
                        ? const [
                            Color(0xFF1B283D),
                            Color(0xFF141D2B),
                          ]
                        : const [
                            Color(0xFFE6F0FA),
                            Color(0xFFFFFFFF),
                          ],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border, width: 0.9),
                ),
                child: Column(
                  children: [
                    Hero(
                      tag: 'book_cover_${widget.book.id}',
                      child: _buildGalleryHeroCover(hasCover),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.book.isFree || _isPurchased
                          ? 'ẤN PHẨM ĐÃ SẴN SÀNG ĐỌC'
                          : 'ẤN PHẨM BẢN QUYỀN SỐ',
                      style: TextStyle(
                        fontFamily: AppColors.monoFont,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5,
                        color: colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // 2. Tiêu đề Serif & Tác giả
            Text(
              widget.book.title,
              style: TextStyle(
                fontFamily: AppColors.serifFont,
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.book.author.toUpperCase(),
              style: TextStyle(
                fontFamily: AppColors.monoFont,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                color: colors.accent,
              ),
            ),
            const SizedBox(height: 20),

            // 3. Dải Metadata Monospace phân tách bằng đường kẻ mảnh 0.8px
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                border: Border.symmetric(
                  horizontal: BorderSide(color: colors.border, width: 0.8),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildMinimalMetric(
                      'CHỦ ĐỀ',
                      (widget.book.categories != null && widget.book.categories!.isNotEmpty)
                          ? widget.book.categories!.split(',').first.trim()
                          : 'Kinh điển',
                      colors,
                    ),
                  ),
                  Container(width: 0.8, height: 26, color: colors.border),
                  Expanded(
                    child: _buildMinimalMetric(
                      'BẢN QUYỀN',
                      (widget.book.isFree || _isPurchased) ? 'Đã mở khóa' : _formatPrice(widget.book.price),
                      colors,
                    ),
                  ),
                  Container(width: 0.8, height: 26, color: colors.border),
                  Expanded(
                    child: _buildMinimalMetric(
                      'ƯỚC TÍNH',
                      '~45 phút đọc',
                      colors,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 4. Nội dung giới thiệu & Thông tin ấn phẩm
            _buildFormattedDescription(cleanDescription, colors),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.border, width: 0.8)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: (widget.book.isFree || _isPurchased)
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_canSaveOffline) ...[
                    _buildOfflineButton(),
                    const SizedBox(height: 8),
                  ],
                  ElevatedButton(
                    onPressed: _handleBookAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandMain,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Đọc ấn phẩm',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ReaderScreen(
                              book: widget.book,
                              isPreview: true,
                            ),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        side: BorderSide(color: colors.accent, width: 1.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: Text(
                        'Đọc thử',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: ElevatedButton(
                      onPressed: _isCreatingOrder ? null : _handleBookAction,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandMain,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        elevation: 0,
                      ),
                      child: _isCreatingOrder
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white),
                            )
                          : Text(
                              'Mua • ${_formatPrice(widget.book.price)}',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildGalleryHeroCover(bool hasCover) {
    return BookCoverWidget(
      coverUrl: hasCover ? widget.book.coverUrl : null,
      title: widget.book.title,
      author: widget.book.author,
      width: 150,
      height: 225,
      hasSpineCrease: true,
      hasShadow: true,
      highElevation: true,
    );
  }

  Widget _buildMinimalMetric(String label, String value, AppThemeColors colors) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: AppColors.monoFont,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value.length > 14 ? '${value.substring(0, 12)}...' : value,
          style: TextStyle(
            fontFamily: AppColors.serifFont,
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildFormattedDescription(String rawText, AppThemeColors colors) {
    final parts = rawText.split('ℹ️');
    final summaryPart = parts.first
        .replaceAll(RegExp(r'📖\s*TÓM TẮT NỘI DUNG\s*\(SUMMARY\)\s*:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'📖\s*SUMMARY\s*\(TÓM TẮT NỘI DUNG\)\s*:\s*', caseSensitive: false), '')
        .replaceAll('📖', '')
        .trim();

    final aboutRaw = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final aboutLines = aboutRaw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.startsWith('•'))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'GIỚI THIỆU TÁC PHẨM',
          style: TextStyle(
            fontFamily: AppColors.monoFont,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.5,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          summaryPart.isNotEmpty ? summaryPart : rawText.replaceAll('📖', '').replaceAll('ℹ️', ''),
          textAlign: TextAlign.justify,
          style: TextStyle(
            fontFamily: AppColors.serifFont,
            fontSize: 15.5,
            color: colors.textPrimary,
            height: 1.72,
          ),
        ),
        if (aboutLines.isNotEmpty) ...[
          const SizedBox(height: 28),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 20),
          Text(
            'THÔNG TIN ẤN PHẨM',
            style: TextStyle(
              fontFamily: AppColors.monoFont,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.5,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          ...aboutLines.map((line) {
            final cleanLine = line.substring(1).trim();
            final colonIndex = cleanLine.indexOf(':');
            if (colonIndex > 0) {
              final label = cleanLine.substring(0, colonIndex).trim();
              final val = cleanLine.substring(colonIndex + 1).trim();
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 124,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: AppColors.monoFont,
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        val,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                cleanLine,
                style: TextStyle(fontSize: 13.5, height: 1.45, color: colors.textSecondary),
              ),
            );
          }),
        ],
      ],
    );
  }
}
