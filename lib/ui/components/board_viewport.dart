import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The server and the exported PNG always see the entire board. Only this
/// viewport moves. Points are converted back to fractions of the full sheet.
class BoardViewport extends StatefulWidget {
  const BoardViewport({
    super.key,
    required this.aspect,
    required this.pan,
    required this.startFitted,
    this.showGrid = false,
    this.overlayBuilder,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.onCancel,
    required this.onZoom,
    required this.child,
  });
  final double aspect;
  final bool pan, startFitted, showGrid;
  final void Function(Offset point, Size visibleSize) onStart;
  final ValueChanged<Offset> onMove, onEnd;
  final VoidCallback onCancel;
  final ValueChanged<int> onZoom;

  /// Controls follow the sheet but use screen-sized touch targets.
  final Widget Function(Rect sheet)? overlayBuilder;
  final Widget child;
  @override
  State<BoardViewport> createState() => BoardViewportState();
}

class BoardViewportState extends State<BoardViewport> {
  final _touches = <int, Offset>{};
  Size _view = Size.zero, _sheet = Size.zero;
  Offset _focus = const Offset(.5, .5);
  double _zoom = 1;
  int _reportedZoom = 0;
  bool _drawing = false;
  late bool _cover = !widget.startFitted;
  double get _fill =>
      math.max(_view.width / _sheet.width, _view.height / _sheet.height);
  Size get _scaled => _sheet * _zoom;
  Offset get _center => _view.center(Offset.zero);
  Offset get _origin =>
      _center - Offset(_focus.dx * _scaled.width, _focus.dy * _scaled.height);
  Offset _point(Offset position) {
    final d = position - _origin;
    return Offset(d.dx / _scaled.width, d.dy / _scaled.height);
  }

  Offset _clamp(Offset p) => Offset(p.dx.clamp(0, 1), p.dy.clamp(0, 1));
  void _bound() {
    double bound(double v, double ratio) {
      final edge = math.min(.5, ratio / 2);
      return v.clamp(edge, 1 - edge);
    }

    _focus = Offset(
      bound(_focus.dx, _view.width / _scaled.width),
      bound(_focus.dy, _view.height / _scaled.height),
    );
  }

  void fit({bool fill = false}) {
    if (_view.isEmpty) return;
    _cancel();
    setState(() {
      _cover = fill;
      _zoom = fill ? _fill : 1;
      _focus = const Offset(.5, .5);
    });
  }

  void _cancel() {
    if (_drawing) widget.onCancel();
    _drawing = false;
    _touches.clear();
  }

  void _down(PointerDownEvent e) {
    _touches[e.pointer] = e.localPosition;
    if (_touches.length > 1) {
      if (_drawing) widget.onCancel();
      _drawing = false;
      return;
    }
    if (widget.pan || !(_origin & _scaled).contains(e.localPosition)) return;
    _drawing = true;
    widget.onStart(_clamp(_point(e.localPosition)), _scaled);
  }

  (Offset, double) get _gesture {
    final a = _touches.values.first;
    if (_touches.length == 1) return (a, 0);
    final b = _touches.values.elementAt(1);
    return ((a + b) / 2, (a - b).distance);
  }

  void _move(PointerMoveEvent e) {
    if (!_touches.containsKey(e.pointer)) return;
    final (before, distance) = _gesture;
    _touches[e.pointer] = e.localPosition;
    if (_drawing) {
      widget.onMove(_clamp(_point(e.localPosition)));
      return;
    }
    if (_touches.length == 1 && !widget.pan) return;
    final (after, next) = _gesture;
    final anchor = _point(before);
    setState(() {
      if (distance > 1 && next > 1) {
        _cover = false;
        _zoom = (_zoom * next / distance).clamp(1, math.max(8.0, _fill));
      }
      final delta = after - _center;
      _focus =
          anchor - Offset(delta.dx / _scaled.width, delta.dy / _scaled.height);
      _bound();
    });
  }

  void _up(PointerUpEvent e) {
    if (_touches.remove(e.pointer) == null || !_drawing) return;
    _drawing = false;
    widget.onEnd(_clamp(_point(e.localPosition)));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final view = c.biggest;
      if (view.isEmpty) return const SizedBox.shrink();
      final fit = applyBoxFit(
        BoxFit.contain,
        Size(widget.aspect, 1),
        view,
      ).destination;
      if (view != _view || fit != _sheet) {
        _view = view;
        _sheet = fit;
        if (_cover) _zoom = _fill;
        _bound();
        if (_touches.isNotEmpty) {
          final cancel = _drawing;
          _drawing = false;
          _touches.clear();
          if (cancel) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.onCancel();
            });
          }
        }
      }
      // Report 100% at the opening scale, in either orientation.
      final percent = (100 * _zoom / (widget.startFitted ? 1 : _fill)).round();
      if (percent != _reportedZoom) {
        _reportedZoom = percent;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onZoom(percent);
        });
      }
      final drawing = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: (_) => _cancel(),
        child: ClipRect(
          child: Stack(
            children: [
              if (widget.showGrid)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: BoardGrid(_origin & _scaled)),
                  ),
                ),
              Positioned.fromRect(
                rect: _origin & _sheet,
                child: Transform.scale(
                  scale: _zoom,
                  alignment: Alignment.topLeft,
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          drawing,
          // Keep editor gestures out of the drawing listener.
          if (widget.overlayBuilder case final overlay?)
            overlay(_origin & _scaled),
        ],
      );
    },
  );
}

/// Local drawing guide. Only paint the visible dots, even at maximum zoom.
class BoardGrid extends CustomPainter {
  const BoardGrid(this.sheet);
  final Rect sheet;

  @override
  void paint(Canvas canvas, Size size) {
    final visible = sheet.intersect(Offset.zero & size);
    if (visible.isEmpty) return;
    canvas.drawRect(visible, Paint()..color = Colors.white);
    // Subdivide at powers of two so existing dots stay anchored to the ink.
    var step = sheet.width / 48;
    while (step > 24) {
      step /= 2;
    }
    while (step < 12) {
      step *= 2;
    }
    final dots = <Offset>[];
    final firstX = sheet.left >= 0 ? sheet.left : sheet.left % step;
    final firstY = sheet.top >= 0 ? sheet.top : sheet.top % step;
    for (double x = firstX; x < visible.right; x += step) {
      for (double y = firstY; y < visible.bottom; y += step) {
        dots.add(Offset(x, y));
      }
    }
    canvas.drawPoints(
      ui.PointMode.points,
      dots,
      Paint()
        ..color = const Color(0xffd4e5ed)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(BoardGrid oldDelegate) => sheet != oldDelegate.sheet;
}
