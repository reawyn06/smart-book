import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    this.name,
    this.imageUrl,
    required this.size,
  });

  final String? name;
  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final label = name?.trim() ?? '';
    final fallback = label.isEmpty
        ? Icon(Icons.person_outline_rounded, size: size * 0.55)
        : Text(label.characters.first.toUpperCase());

    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: ColoredBox(
          color: colors.primary.withValues(alpha: 0.14),
          child: Center(
            child: DefaultTextStyle(
              style: TextStyle(
                color: colors.textMain,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
              ),
              child: imageUrl == null || imageUrl!.isEmpty
                  ? fallback
                  : Image.network(
                      imageUrl!,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      errorBuilder: (_, _, _) => fallback,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
