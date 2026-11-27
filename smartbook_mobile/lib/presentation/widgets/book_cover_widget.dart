import 'dart:ui';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';

/// Component nguyên tử BookCoverWidget — Tái hiện tính vật liệu (Digital Materiality)
/// của bìa sách theo tiêu chuẩn mỹ thuật Apple Books:
/// - Tỷ lệ vàng sách giấy chuẩn 2:3
/// - Nếp gấp gáy sách chân thực (Spine Crease)
/// - Dải bóng đổ mềm đa tầng chân thực (Multi-layered Soft Shadow)
/// - Fallback trang nhã với vân giấy biên tập khi không có ảnh
class BookCoverWidget extends StatelessWidget {
  final String? coverUrl;
  final String title;
  final String? author;
  final double? width;
  final double? height;
  final double aspectRatio;
  final bool hasSpineCrease;
  final bool hasShadow;
  final bool highElevation;
  final String? heroTag;
  final BorderRadius? borderRadius;
  final String? badgeText;
  final double? progressRatio;
  final VoidCallback? onTap;

  const BookCoverWidget({
    super.key,
    required this.coverUrl,
    required this.title,
    this.author,
    this.width,
    this.height,
    this.aspectRatio = 2 / 3,
    this.hasSpineCrease = true,
    this.hasShadow = true,
    this.highElevation = false,
    this.heroTag,
    this.borderRadius,
    this.badgeText,
    this.progressRatio,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final hasValidCover = coverUrl != null && coverUrl!.trim().isNotEmpty;

    // Bo góc bất đối xứng mô phỏng gáy sách phẳng bên trái và nếp trang lật bên phải
    final effectiveRadius = borderRadius ??
        const BorderRadius.only(
          topLeft: Radius.circular(2.5),
          bottomLeft: Radius.circular(2.5),
          topRight: Radius.circular(5.5),
          bottomRight: Radius.circular(5.5),
        );

    // Dải bóng đổ mềm đa tầng (Multi-layered Soft Ambient Shadow)
    final List<BoxShadow> effectiveShadows = [];
    if (hasShadow) {
      if (colors.isDark) {
        // Trên nền Dark Mode OLED, bóng đổ mềm ánh xám xanh dịu
        effectiveShadows.addAll([
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.8),
            blurRadius: highElevation ? 24 : 12,
            offset: Offset(0, highElevation ? 10 : 5),
            spreadRadius: highElevation ? 1 : 0,
          ),
          BoxShadow(
            color: const Color(0xFF1E293B).withValues(alpha: 0.28),
            blurRadius: highElevation ? 32 : 16,
            offset: Offset(0, highElevation ? 8 : 4),
          ),
        ]);
      } else {
        // Trên nền Light Warm Paper, bóng đổ đa tầng như đặt trên mặt bàn
        effectiveShadows.addAll([
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: highElevation ? 0.22 : 0.12),
            blurRadius: highElevation ? 20 : 8,
            offset: Offset(0, highElevation ? 10 : 4),
            spreadRadius: highElevation ? 0 : -1,
          ),
          BoxShadow(
            color: const Color(0xFF16324F).withValues(alpha: highElevation ? 0.14 : 0.07),
            blurRadius: highElevation ? 36 : 18,
            offset: Offset(0, highElevation ? 16 : 8),
            spreadRadius: highElevation ? 1 : -2,
          ),
        ]);
      }
    }

    Widget content = Container(
      decoration: BoxDecoration(
        borderRadius: effectiveRadius,
        boxShadow: effectiveShadows,
      ),
      child: ClipRRect(
        borderRadius: effectiveRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Ảnh bìa hoặc Fallback biên tập
            if (hasValidCover)
              Image.network(
                coverUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _buildFallbackCover(colors),
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return _buildLoadingCover(colors);
                },
              )
            else
              _buildFallbackCover(colors),

            // 2. Nếp gấp gáy sách chân thực (Digital Materiality — Spine Crease)
            if (hasSpineCrease)
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: (width != null && width! < 100) ? 12 : 18,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: [0.0, 0.28, 0.58, 1.0],
                      colors: [
                        Color(0x3D000000), // Rãnh gáy sách tối
                        Color(0x0A000000), // Vùng lõm
                        Color(0x33FFFFFF), // Nếp gập phản quang ánh sáng
                        Color(0x00000000), // Hòa tan vào tranh bìa
                      ],
                    ),
                  ),
                ),
              ),

            // 3. Viền mép trang sách bên phải (Right Page Edge Sheen)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: 1.2,
              child: Container(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),

            // 4. Huy hiệu trạng thái góc trên (Được thiết kế siêu tinh tế dạng frosted pill, không xâm lấn bìa sách)
            if (badgeText != null && badgeText!.isNotEmpty)
              Positioned(
                top: 7,
                right: 7,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.32),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        badgeText!,
                        style: const TextStyle(
                          fontFamily: AppTypography.sansFamily,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 5. Vạch tiến độ vi mô ẩn mình dưới chân bìa (Subtle Micro-progress)
            if (progressRatio != null && progressRatio! > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 3,
                child: LinearProgressIndicator(
                  value: progressRatio!.clamp(0.0, 1.0),
                  backgroundColor: Colors.black.withValues(alpha: 0.35),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progressRatio! >= 0.95 ? const Color(0xFF10B981) : colors.primary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // Kích thước hoặc Aspect Ratio cố định
    if (width != null && height != null) {
      content = SizedBox(width: width, height: height, child: content);
    } else if (width != null) {
      content = SizedBox(width: width, child: AspectRatio(aspectRatio: aspectRatio, child: content));
    } else if (height != null) {
      content = SizedBox(height: height, child: AspectRatio(aspectRatio: aspectRatio, child: content));
    } else {
      content = AspectRatio(aspectRatio: aspectRatio, child: content);
    }

    // Tích hợp Hero Animation nếu có heroTag
    if (heroTag != null && heroTag!.isNotEmpty) {
      content = Hero(tag: heroTag!, child: content);
    }

    // Tương tác chạm
    if (onTap != null) {
      content = GestureDetector(onTap: onTap, child: content);
    }

    return content;
  }

  /// Trình diễn bìa sách Fallback mang phong cách bìa vải / giấy mỹ thuật cổ điển
  Widget _buildFallbackCover(AppThemeColors colors) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.isDark
              ? const [Color(0xFF1A2230), Color(0xFF101622)]
              : const [Color(0xFFE8EEF5), Color(0xFFD6E2F0)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxHeight < 110;

          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 6 : 10,
              vertical: isCompact ? 6 : 10,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isCompact) ...[
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(alpha: 0.15),
                    ),
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                ] else
                  Icon(
                    Icons.menu_book_rounded,
                    size: 15,
                    color: colors.primary,
                  ),
                const SizedBox(height: 3),
                Flexible(
                  child: Text(
                    title,
                    maxLines: isCompact ? 2 : 3,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.serifFamily,
                      fontSize: isCompact ? 10 : 11.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textMain,
                      height: 1.2,
                    ),
                  ),
                ),
                if (!isCompact && author != null && author!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    author!.toUpperCase(),
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.monoFamily,
                      fontSize: 8,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Placeholder khi đang tải ảnh
  Widget _buildLoadingCover(AppThemeColors colors) {
    return Container(
      color: colors.surfaceElevated,
      child: Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: colors.primary,
          ),
        ),
      ),
    );
  }
}
