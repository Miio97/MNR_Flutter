import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Quy chuẩn chữ dùng chung cho các màn hình.
abstract final class AppTextStyles {
  static const TextStyle overline = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    height: 1.25,
  );

  static const TextStyle pageTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    height: 1.18,
  );

  static const TextStyle userGreetingName = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    height: 1.2,
  );

  static const TextStyle featuredTitle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    height: 1.25,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    height: 1.25,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  static const TextStyle cardSubtitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle chip = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static const TextStyle button = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    height: 1.2,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );

  static const TextStyle navLabel = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.25,
  );
}

TextStyle type(
  double size, [
  Color color = ink,
  FontWeight weight = FontWeight.w500,
]) => TextStyle(
  fontFamily: 'Be Vietnam Pro',
  fontSize: size,
  height: 1.4,
  color: color,
  fontWeight: weight,
);

Widget label(
  String text, {
  double size = 14,
  Color color = ink,
  bool bold = false,
  int? lines,
  TextAlign? align,
}) => Text(
  text,
  textAlign: align,
  style: type(size, color, bold ? FontWeight.w600 : FontWeight.w400),
  maxLines: lines,
  overflow: lines == null ? null : TextOverflow.ellipsis,
);
