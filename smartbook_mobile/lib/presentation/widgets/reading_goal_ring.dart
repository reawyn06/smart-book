import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_theme.dart';

/// Vòng tròn mục tiêu đọc sách vi mô (Micro Reading Goal Ring) theo phong cách Apple Books.
/// Hiển thị tiến độ hoàn thành mục tiêu đọc hàng ngày với nét vẽ mảnh khảnh tinh tế.
class ReadingGoalRing extends StatelessWidget {
  final double size;
  final VoidCallback? onTap;

  const ReadingGoalRing({
    super.key,
    this.size = 38.0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);

    return ValueListenableBuilder<ReadingCadenceData>(
      valueListenable: ReadingCadenceService.notifier,
      builder: (context, cadence, _) {
        final ratio = cadence.progressRatio;
        final isCompleted = cadence.isGoalCompleted;

        return Tooltip(
          message: 'Mục tiêu đọc sách: ${cadence.todayMinutes}/${cadence.dailyGoalMinutes} phút',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              if (onTap != null) {
                onTap!();
              } else {
                ReadingCadenceService.showGoalPickerModal(context);
              }
            },
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Nền vòng tròn vi mô & Vệt tiến độ
                  CustomPaint(
                    size: Size(size, size),
                    painter: _GoalRingPainter(
                      progress: ratio,
                      trackColor: colors.isDark
                          ? const Color(0xFF27272A)
                          : const Color(0xFFE5E7EB),
                      progressColor: isCompleted
                          ? const Color(0xFF10B981) // Emerald Green khi hoàn thành
                          : colors.primary,
                      strokeWidth: 2.8,
                    ),
                  ),

                  // Biểu tượng trung tâm
                  if (isCompleted)
                    const Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: Color(0xFF10B981),
                    )
                  else
                    Text(
                      '${cadence.todayMinutes}',
                      style: TextStyle(
                        fontFamily: '-apple-system',
                        fontSize: size <= 36 ? 11 : 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: colors.textMain,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GoalRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  _GoalRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // 1. Vẽ vòng nền
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    // 2. Vẽ vòng tiến độ
    if (progress > 0) {
      final progressPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      const startAngle = -math.pi / 2;
      final sweepAngle = 2 * math.pi * progress;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoalRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
