import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/book.dart';
import 'book_cover_widget.dart';

class HeroFocalCard extends StatelessWidget {
  const HeroFocalCard({
    super.key,
    required this.book,
    required this.onTap,
    this.onMoreTap,
    this.progress,
  });

  final Book book;
  final double? progress;
  final VoidCallback onTap;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context) {
    const paper = Color(0xFFF8EEDD);
    const forest = Color(0xFF193B33);
    final position = progress;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Transform.translate(
          offset: Offset(0, (1 - value) * 6),
          child: Opacity(opacity: value, child: child),
        ),
        child: Material(
          color: forest,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final coverWidth = (constraints.maxWidth * .35).clamp(72.0, 150.0);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    BookCoverWidget(
                      coverUrl: book.coverUrl,
                      title: book.title,
                      author: book.author,
                      width: coverWidth,
                      height: coverWidth * 1.5,
                      hasShadow: false,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.serifFamily,
                              fontSize: 25,
                              height: 1.13,
                              fontWeight: FontWeight.w700,
                              color: paper,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            book.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFD1DDD5)),
                          ),
                          if (position != null) ...[
                            const SizedBox(height: 14),
                            LinearProgressIndicator(
                              value: position.clamp(0.0, 1.0),
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(4),
                              color: paper,
                              backgroundColor: const Color(0xFF59736A),
                              semanticsLabel: 'Tiến độ đọc',
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${(position * 100).round()}% đã đọc',
                              style: const TextStyle(color: Color(0xFFD1DDD5), fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 4,
                            children: [
                              FilledButton(
                                onPressed: onTap,
                                style: FilledButton.styleFrom(
                                  backgroundColor: paper,
                                  foregroundColor: forest,
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                ),
                                child: Text(position == null ? 'Xem sách' : 'Đọc tiếp'),
                              ),
                              if (onMoreTap != null)
                                IconButton(
                                  tooltip: 'Chi tiết ấn phẩm',
                                  color: paper,
                                  onPressed: onMoreTap,
                                  icon: const Icon(Icons.arrow_outward_rounded, size: 19),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
