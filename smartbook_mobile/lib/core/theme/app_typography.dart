import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Hệ thống con chữ chuẩn biên tập Apple Books (Editorial Typography)
class AppTypography {
  // Phông chữ tương phản
  static const String serifFamily = AppColors.serifFont;
  static const String sansFamily = AppColors.sansFont;
  static const String monoFamily = AppColors.monoFont;

  /// Tiêu đề cực lớn cho Masthead / Large Title (Georgia Serif)
  static TextStyle displayLarge(Color color) => TextStyle(
        fontFamily: serifFamily,
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.12,
        color: color,
      );

  /// Tiêu đề màn hình chuẩn (30pt)
  static TextStyle displayMedium(Color color) => TextStyle(
        fontFamily: serifFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.15,
        color: color,
      );

  /// Tiêu đề mục sách / Thẻ Hero (Georgia Serif)
  static TextStyle headlineMedium(Color color) => TextStyle(
        fontFamily: serifFamily,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.25,
        color: color,
      );

  /// Tiêu đề nhóm nhỏ (Sans-serif trung tính)
  static TextStyle titleMedium(Color color) => TextStyle(
        fontFamily: sansFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: color,
      );

  /// Văn bản nội dung đọc (Sans-serif thoáng đãng)
  static TextStyle bodyMedium(Color color) => TextStyle(
        fontFamily: sansFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color,
      );

  /// Nhãn vi mô & Monospace (Quiet Gamification / Metrics)
  static TextStyle labelMono(Color color, {double fontSize = 10.5, double letterSpacing = 1.2}) =>
      TextStyle(
        fontFamily: monoFamily,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        letterSpacing: letterSpacing,
        color: color,
      );

  /// Nhãn phụ Sans-serif (Tác giả, trạng thái)
  static TextStyle labelSmall(Color color) => TextStyle(
        fontFamily: sansFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: color,
      );
}
