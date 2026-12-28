import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Opaque controls float over the drawing without passing touches to the ink.
class BoardPanel extends StatelessWidget {
  const BoardPanel({super.key, required this.child, this.radius = 20});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final border = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: border,
        boxShadow: const [
          BoxShadow(
            color: Color(0x1c19364a),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x0d19364a),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.border, width: .8),
          borderRadius: border,
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class BoardToolbar extends StatelessWidget {
  const BoardToolbar({super.key, required this.landscape, required this.tools});
  final bool landscape;
  final List<Widget> tools;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final available =
          (landscape ? constraints.maxHeight : constraints.maxWidth) - 12;
      // Wrap only when even compact touch targets cannot fit in one rail.
      final runs = (tools.length * 40 / math.max(1, available)).ceil().clamp(
        1,
        tools.length,
      );
      final perRun = (tools.length / runs).ceil();
      final extent = (available / perRun).clamp(0.0, landscape ? 52.0 : 62.0);
      return BoardPanel(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Wrap(
            direction: landscape ? Axis.vertical : Axis.horizontal,
            alignment: WrapAlignment.center,
            children: [
              for (final tool in tools)
                SizedBox(
                  width: landscape ? 44 : extent,
                  height: landscape ? extent : 44,
                  child: Center(
                    child: SizedBox.square(
                      dimension: math.min(44, extent),
                      child: tool,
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

class BoardPalette extends StatelessWidget {
  const BoardPalette({
    super.key,
    required this.color,
    required this.width,
    required this.onColor,
    required this.onWidth,
  });

  static const colors = [
    Color(0xff087557),
    Color(0xff113a60),
    Color(0xff2189ef),
    Color(0xffff715f),
    Color(0xffeeb100),
  ];
  static String label(Color color) =>
      'Màu #${color.toARGB32().toRadixString(16).substring(2)}';

  final Color color;
  final int width;
  final ValueChanged<Color> onColor;
  final ValueChanged<int> onWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return BoardPanel(
      radius: 28,
      child: SizedBox(
        width: 352,
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final swatch in colors)
                Expanded(
                  child: Semantics(
                    selected: color == swatch,
                    child: IconButton(
                      tooltip: label(swatch),
                      padding: EdgeInsets.zero,
                      onPressed: () => onColor(swatch),
                      icon: CircleAvatar(
                        radius: 12,
                        backgroundColor: swatch,
                        child: color == swatch
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              VerticalDivider(
                width: 10,
                indent: 12,
                endIndent: 12,
                color: tokens.border,
              ),
              for (final n in [2, 5, 10])
                Expanded(
                  child: Semantics(
                    selected: n == width,
                    child: IconButton(
                      tooltip: '$n px',
                      padding: EdgeInsets.zero,
                      onPressed: () => onWidth(n),
                      icon: Container(
                        width: 24,
                        height: n * .6 + .6,
                        decoration: BoxDecoration(
                          color: n == width
                              ? tokens.primary
                              : tokens.textPrimary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class BoardEraserIcon extends StatelessWidget {
  const BoardEraserIcon({super.key});

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -math.pi / 4,
    child: Container(
      width: 23,
      height: 13,
      decoration: BoxDecoration(
        border: Border.all(width: 2, color: IconTheme.of(context).color!),
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}
