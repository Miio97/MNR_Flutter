import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../model/board_stroke.dart';
import '../theme/app_colors.dart';
import 'board_controls.dart';
import 'board_painter.dart';

/// The field stays readable at any scale. Its preview is painted in board units.
class BoardTextEditor extends StatefulWidget {
  const BoardTextEditor({
    super.key,
    required this.sheet,
    required this.initial,
    required this.onPreview,
    required this.onSave,
    required this.onCancel,
  });

  final Rect sheet;
  final BoardStroke initial;
  final ValueChanged<BoardStroke> onPreview, onSave;
  final VoidCallback onCancel;

  @override
  State<BoardTextEditor> createState() => _BoardTextEditorState();
}

class _BoardTextEditorState extends State<BoardTextEditor> {
  late final _input = TextEditingController(text: widget.initial.text);
  late BoardStroke _preview = widget.initial;
  late Offset _anchor = widget.initial.points.first;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _update() {
    final item = widget.initial.copy(text: _input.text.trim());
    final point = BoardPainter.textOrigin(
      item,
      _anchor,
      widget.sheet.size.aspectRatio,
    );
    setState(() => _preview = item.copy(points: [point]));
    widget.onPreview(_preview);
  }

  void _drag(DragUpdateDetails details) {
    final sheet = widget.sheet;
    final delta = details.delta;
    _anchor =
        _preview.points.first +
        Offset(delta.dx / sheet.width, delta.dy / sheet.height);
    _update();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final size = constraints.biggest;
      final sheet = widget.sheet;
      final p = _preview.points.first;
      final anchor =
          sheet.topLeft + Offset(p.dx * sheet.width, p.dy * sheet.height);
      final width = math.min(
        size.height < 160 ? 240.0 : 264.0,
        size.width - 16,
      );
      const height = 56.0;
      var left = anchor.dx - width / 2;
      var top = anchor.dy >= height + 18
          ? anchor.dy - height - 10
          : anchor.dy + _preview.width * sheet.width / 960 * 1.2 + 8;
      // With the landscape keyboard open the field may only fit beside the text.
      if (top + height > size.height && size.width >= width * 2 + 24) {
        left = anchor.dx > width + 16 ? 8 : size.width - width - 8;
        top = anchor.dy - height / 2;
      }
      final canSave = _preview.text.isNotEmpty && _preview.text.length <= 200;
      final colors = AppColors.of(context);
      return Stack(
        children: [
          Positioned(
            left: anchor.dx - 4,
            top: anchor.dy - 4,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white),
                ),
                child: const SizedBox.square(dimension: 9),
              ),
            ),
          ),
          Positioned(
            left: left.clamp(8.0, size.width - width - 8),
            top: top.clamp(0.0, math.max(0.0, size.height - height)),
            width: width,
            height: height,
            child: BoardPanel(
              radius: 16,
              child: Row(
                children: [
                  Tooltip(
                    message: 'Di chuyển chữ',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanUpdate: _drag,
                      child: SizedBox(
                        width: 42,
                        height: height,
                        child: Icon(
                          Icons.open_with_rounded,
                          size: 21,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      autofocus: true,
                      maxLines: 2,
                      minLines: 1,
                      maxLength: 200,
                      onChanged: (_) => _update(),
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.25,
                        color: colors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Nhập chữ…',
                        isCollapsed: true,
                        filled: false,
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hủy chỉnh sửa',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: widget.onCancel,
                  ),
                  IconButton.filled(
                    tooltip: 'Lưu chữ',
                    icon: const Icon(Icons.check_rounded, size: 21),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    onPressed: canSave ? () => widget.onSave(_preview) : null,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}
