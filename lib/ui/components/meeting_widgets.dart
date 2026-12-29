import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_button.dart';
export '../theme/app_theme.dart';
export 'app_button.dart';
export 'user_avatar.dart';

BoxDecoration box([
  Color color = surface,
  double radius = 16,
  Color edge = line,
]) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: edge),
);
Widget badge(String text, {Color color = mint, Color fill = tint}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  decoration: box(fill, 16, Colors.transparent),
  child: label(text, size: 12, color: color, lines: 1),
);

Widget row(
  String name,
  String sub, {
  String? icon,
  Widget? leading,
  Widget? end,
  VoidCallback? tap,
  Color fill = surface,
  Color color = ink,
}) {
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: box(fill, 16, fill == surface ? line : fill),
        child: Row(
          spacing: 10,
          children: [
            if (leading != null)
              leading
            else if (icon != null)
              if (fill != surface)
                glyph(icon, 18, color)
              else
                iconBox(icon, color == pink ? 5 : 0),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    name,
                    style: type(14, color),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (sub.isNotEmpty)
                    label(sub, size: 12, color: fill == surface ? muted : ink),
                ],
              ),
            ),
            if (end != null) end else if (tap != null) glyph('174f77f6', 14),
          ],
        ),
      ),
    ),
  );
}

Widget iconBox(String icon, int color, {IconData? symbol}) {
  final foreground = const [
    mint,
    gold,
    Color(0xff156290),
    Color(0xff3054a0),
    Color(0xff68459c),
    pink,
    Color(0xff9a3467),
  ][color];
  return Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const [
        tint,
        warningTint,
        Color(0xffe1f3ff),
        Color(0xffe6edff),
        Color(0xfff0eaff),
        dangerTint,
        Color(0xffffe9f3),
      ][color],
      borderRadius: BorderRadius.circular(13),
    ),
    child: symbol != null
        ? Icon(symbol, size: 23, color: foreground)
        : glyph(icon, 19, foreground),
  );
}
