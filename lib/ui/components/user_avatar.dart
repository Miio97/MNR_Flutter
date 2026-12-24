import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Ảnh đại diện người dùng: hiển thị ảnh thật (`Uint8List`) từ server hoặc fallback chữ cái đầu.
class UserAvatar extends StatelessWidget {
  final String initials;
  final Uint8List? imageBytes;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final double borderWidth;

  const UserAvatar({
    super.key,
    required this.initials,
    this.imageBytes,
    this.size = 44,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.borderWidth = 0,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final bg = backgroundColor ?? tokens.mintSoft;
    final fg = foregroundColor ?? tokens.primary;
    final bytes = imageBytes;

    Widget fallback() => Text(
      initials.toUpperCase(),
      style: TextStyle(
        fontSize: size * 0.36,
        fontWeight: FontWeight.w800,
        color: fg,
        letterSpacing: -0.2,
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: borderWidth > 0
            ? Border.all(
                color: borderColor ?? tokens.surface,
                width: borderWidth,
              )
            : null,
      ),
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      child: bytes != null && bytes.isNotEmpty
          ? Image.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback(),
            )
          : fallback(),
    );
  }
}

Widget avatar(int? image, String name, {double size = 38}) => CircleAvatar(
  radius: size / 2,
  backgroundColor: tint,
  foregroundImage: image == null
      ? null
      : ResizeImage(
          AssetImage('assets/images/meeting/person$image.png'),
          width: 140,
        ),
  child: label(name.characters.first, size: size * .4, color: mint, bold: true),
);
