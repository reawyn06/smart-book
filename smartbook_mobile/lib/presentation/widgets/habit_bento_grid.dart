import 'package:flutter/material.dart';
import '../../core/services/reading_cadence_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';

/// Khối Bento nhịp điệu đọc (Habit Bento Blocks) theo chuẩn phong cách Apple Books.
/// Thiết kế thanh lịch, súc tích, loại bỏ hoàn toàn các chi tiết rườm rà thừa thãi:
/// - Khối 1: Mục tiêu số phút đọc trong ngày với thanh tiến độ vi mô siêu mảnh
/// - Khối 2: Chuỗi ngày đọc liên tục với số ngày uy nghi và trạng thái khích lệ (không dùng thanh 7 ngày phi logic)
class HabitBentoGrid extends StatelessWidget {
  const HabitBentoGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);

    return ValueListenableBuilder<ReadingCadenceData>(
      valueListenable: ReadingCadenceService.notifier,
      builder: (context, cadence, _) {
        final remaining = cadence.dailyGoalMinutes - cadence.todayMinutes;
        final isCompleted = cadence.isGoalCompleted;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Khối 1: Mục tiêu số phút đọc trong ngày (Goal Block)
                Expanded(
                  flex: 6,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => ReadingCadenceService.showGoalPickerModal(context),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colors.isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE5E7EB),
                          width: 0.85,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Header Icon
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: (isCompleted
                                      ? const Color(0xFF10B981)
                                      : colors.primary)
                                  .withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.timer_outlined,
                              size: 16,
                              color: isCompleted
                                  ? const Color(0xFF10B981)
                                  : colors.primary,
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Số liệu chính (Hero Metric)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MỤC TIÊU HÔM NAY',
                                style: TextStyle(
                                  fontFamily: AppTypography.sansFamily,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: colors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '${cadence.todayMinutes}',
                                    style: TextStyle(
                                      fontFamily: AppTypography.serifFamily,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textMain,
                                    ),
                                  ),
                                  Text(
                                    ' / ${cadence.dailyGoalMinutes} phút',
                                    style: TextStyle(
                                      fontFamily: AppTypography.sansFamily,
                                      fontSize: 12,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Thanh tiến độ vi mô siêu mảnh & Trạng thái súc tích
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: cadence.progressRatio,
                                  minHeight: 2.5,
                                  backgroundColor: colors.isDark
                                      ? const Color(0xFF27272A)
                                      : const Color(0xFFE5E7EB),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isCompleted
                                        ? const Color(0xFF10B981)
                                        : colors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isCompleted
                                    ? 'Hoàn thành'
                                    : 'Còn $remaining phút',
                                style: TextStyle(
                                  fontFamily: AppTypography.sansFamily,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: isCompleted
                                      ? const Color(0xFF10B981)
                                      : colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Khối 2: Chuỗi ngày đọc liên tục (Streak Block)
                Expanded(
                  flex: 5,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => ReadingCadenceService.showGoalPickerModal(context),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colors.isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE5E7EB),
                          width: 0.85,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Header Icon
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.local_fire_department_rounded,
                              size: 16,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Số liệu chính (Hero Metric)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CHUỖI DUY TRÌ',
                                style: TextStyle(
                                  fontFamily: AppTypography.sansFamily,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: colors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '${cadence.streakDays}',
                                    style: TextStyle(
                                      fontFamily: AppTypography.serifFamily,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textMain,
                                    ),
                                  ),
                                  Text(
                                    ' ngày',
                                    style: TextStyle(
                                      fontFamily: AppTypography.sansFamily,
                                      fontSize: 12,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Dòng trạng thái khích lệ thói quen đọc (không progress bar 7 ngày phi logic)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2.5),
                              const SizedBox(height: 6),
                              Text(
                                cadence.streakDays > 0
                                    ? 'Duy trì liên tục'
                                    : 'Bắt đầu hôm nay',
                                style: TextStyle(
                                  fontFamily: AppTypography.sansFamily,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: cadence.streakDays > 0
                                      ? const Color(0xFFF59E0B)
                                      : colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
