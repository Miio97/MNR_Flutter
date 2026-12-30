import 'package:material_ui/material_ui.dart';

import '../../controller/board_presence.dart';

class BoardPointers extends StatelessWidget {
  const BoardPointers(this.presence, this.sheet, {super.key});
  final BoardPresence presence;
  final Rect sheet;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder(
      valueListenable: presence,
      builder: (_, pointers, _) => LayoutBuilder(
        builder: (_, box) {
          final children = <Widget>[];
          for (final MapEntry(key: id, value: cursor) in pointers.entries) {
            final p =
                sheet.topLeft +
                Offset(
                  cursor.point.dx * sheet.width,
                  cursor.point.dy * sheet.height,
                );
            if (!(Offset.zero & box.biggest).inflate(4).contains(p)) continue;
            final color = id.isEmpty
                ? Colors.red
                : HSLColor.fromAHSL(
                    1,
                    (id.hashCode % 360).toDouble(),
                    .8,
                    .34,
                  ).toColor();
            children.add(
              Positioned(
                left: p.dx - 6,
                top: p.dy - 6,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        blurRadius: 6,
                        spreadRadius: 2,
                        color: color.withAlpha(100),
                      ),
                    ],
                  ),
                ),
              ),
            );
            if (id.isNotEmpty) {
              children.add(
                Positioned(
                  left: (p.dx + 9).clamp(
                    0.0,
                    (box.maxWidth - 120).clamp(0.0, box.maxWidth),
                  ),
                  top: p.dy > box.maxHeight - 42 ? p.dy - 36 : p.dy + 8,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 118),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      cursor.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              );
            }
          }
          return Stack(children: children);
        },
      ),
    ),
  );
}
