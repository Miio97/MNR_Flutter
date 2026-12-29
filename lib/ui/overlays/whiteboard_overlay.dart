import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:share_plus/share_plus.dart';

import '../../controller/board_controller.dart';
import '../../controller/file_controller.dart';
import '../../controller/media_controller.dart';
import '../../model/board_stroke.dart';
import '../../model/meeting_file.dart';
import '../components/board_painter.dart';
import '../components/board_pointers.dart';
import '../components/board_controls.dart';
import '../components/board_text_editor.dart';
import '../components/board_viewport.dart';
import '../theme/app_colors.dart';

/// Keep the ink and video inside the same zoom transform and aspect ratio.
class AnnotatedPresentation extends StatelessWidget {
  const AnnotatedPresentation(this.renderer, this.board, {super.key});
  final RTCVideoRenderer renderer;
  final BoardController? board;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: renderer,
    builder: (_, _) => Center(
      child: AspectRatio(
        aspectRatio: renderer.value.aspectRatio > 0
            ? renderer.value.aspectRatio
            : 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RTCVideoView(
              renderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
            ),
            if (board case final layer?)
              IgnorePointer(
                child: ListenableBuilder(
                  listenable: layer,
                  builder: (_, _) => CustomPaint(
                    painter: BoardPainter(layer.strokes, const {}),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class WhiteboardOverlay extends StatefulWidget {
  const WhiteboardOverlay({
    super.key,
    required this.board,
    required this.files,
    this.renderer,
    this.media,
  });
  final BoardController board;
  final FileController files;
  final RTCVideoRenderer? renderer;
  final MediaController? media;
  @override
  State<WhiteboardOverlay> createState() => _WhiteboardState();
}

class _WhiteboardState extends State<WhiteboardOverlay> {
  BoardController get board => widget.board;
  final _images = <String, ui.Image>{};
  final _loading = <String>{};
  final _failed = <String>{};
  RTCVideoRenderer? _preview;
  RTCVideoRenderer? get _renderer => widget.renderer ?? _preview;
  String tool = 'PEN';
  Color color = BoardPalette.colors.first;
  bool _paletteOpen = true;
  int width = 5;
  bool fill = false;
  final _draft = ValueNotifier<BoardStroke?>(null);
  final _viewport = GlobalKey<BoardViewportState>();
  final _zoom = ValueNotifier<int>(100);
  Offset? _start;
  BoardStroke? _textTarget;
  BoardStroke? _editing;
  Offset _imageOrigin = Offset.zero;
  BoardStroke? _selected;
  bool _resizing = false;
  int _textSize = 32;
  bool _full = false;
  int eraserWidth = 20;
  String? message;
  Size area = Size.zero;
  bool get canEdit => board.canDraw && !board.busy && !board.closed;
  bool get _canStart =>
      {'PEN', 'RUBBER', 'RECT', 'ELLIPSE', 'ARROW', 'LINE'}.contains(tool)
      ? board.acceptsStroke
      : canEdit;
  static const tools = {
    'SELECT': (Icons.near_me_outlined, 'Chọn đối tượng'),
    'LASER': (Icons.adjust, 'Con trỏ laser'),
    'PAN': (Icons.pan_tool_outlined, 'Kéo'),
    'RUBBER': (Icons.auto_fix_normal, 'Tẩy một phần'),
    'PEN': (Icons.edit_outlined, 'Bút'),
    'LINE': (Icons.horizontal_rule, 'Đường thẳng'),
    'ARROW': (Icons.north_east, 'Mũi tên'),
    'RECT': (Icons.crop_square, 'Chữ nhật'),
    'ELLIPSE': (Icons.circle_outlined, 'Elip'),
    'TEXT': (Icons.title, 'Văn bản'),
    'IMAGE': (Icons.image_outlined, 'Ảnh trong phòng'),
    'ERASE': (Icons.auto_fix_normal, 'Xóa nét'),
  };

  @override
  void initState() {
    super.initState();
    board.addListener(_changed);
    widget.files.addListener(_loadImages);
    widget.media?.addListener(_checkSource);
    if (board.screen &&
        widget.renderer == null &&
        widget.media?.sharingAppOnly == true) {
      unawaited(_openPreview());
    }
    _loadImages();
  }

  // Full-screen capture would recursively display this editor.
  Future<void> _openPreview() async {
    final renderer = RTCVideoRenderer();
    final stream = widget.media?.screen.stream;
    if (stream == null) return;
    try {
      await renderer.initialize();
      if (!mounted || board.closed || widget.media?.screen.stream != stream) {
        return;
      }
      renderer.srcObject = stream;
      setState(() => _preview = renderer);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Không có bản xem trước. Bạn vẫn có thể vẽ trên lớp chú thích.',
        );
      }
    } finally {
      if (_preview != renderer) await renderer.dispose();
    }
  }

  void _checkSource() {
    if (!mounted || !board.screen) return;
    if (board.closed ||
        widget.renderer != widget.media?.remoteScreen ||
        (widget.renderer == null && widget.media?.sharing != true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      });
    }
  }

  void _changed() {
    if (!mounted) return;
    final target = _textTarget;
    if (_selected case final previous?) {
      final current = board.strokes
          .where((item) => item.id == previous.id)
          .firstOrNull;
      if (!board.canDraw || current != previous) {
        if (_draft.value?.id == previous.id) _cancel();
        _selected = board.canDraw ? current : null;
      }
    }
    if (!board.canDraw ||
        (target != null &&
            (!board.owns(target) || !board.strokes.contains(target)))) {
      if (_editing != null && board.canDraw) {
        message = 'Văn bản đã thay đổi. Hãy chọn lại để sửa.';
      }
      _editing = null;
      _cancel();
    }
    _loadImages();
    setState(() {});
  }

  @override
  void dispose() {
    _draft.dispose();
    _zoom.dispose();
    board.removeListener(_changed);
    widget.files.removeListener(_loadImages);
    widget.media?.removeListener(_checkSource);
    unawaited(_preview?.dispose());
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  Iterable<MeetingFile> get _pictures => widget.files.files.where(
    (f) =>
        f.transport != 'rtc' &&
        f.id > 0 &&
        f.sizeBytes <= 512 * 1024 &&
        ['image/png', 'image/jpeg'].contains(f.mimeType),
  );
  void _loadImages() {
    if (!mounted || board.screen || board.closed) return;
    final ids = board.strokes
        .where((s) => s.kind == 'IMAGE')
        .map((s) => s.text)
        .toSet();
    for (final id in _images.keys.toList()) {
      if (!ids.contains(id)) _images.remove(id)?.dispose();
    }
    for (final id in ids) {
      if (_images.containsKey(id) ||
          _loading.contains(id) ||
          _failed.contains(id)) {
        continue;
      }
      final file = _pictures.where((f) => f.id.toString() == id).firstOrNull;
      if (file == null) continue;
      _loading.add(id);
      scheduleMicrotask(() async {
        try {
          if (!mounted || board.closed) return;
          await widget.files.downloadAndExport(file, export: false);
          if (!mounted || board.closed) return;
          final path = widget.files.downloadStateOf(file.catalogKey).savedPath;
          if (path == null) throw const FormatException();
          final bytes = await File(path).readAsBytes();
          final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
          final codec = await ui.instantiateImageCodecWithSize(
            buffer,
            getTargetSize: (w, h) {
              if (w <= 1024 && h <= 1024) {
                return ui.TargetImageSize(width: w, height: h);
              }
              return w >= h
                  ? ui.TargetImageSize(width: 1024)
                  : ui.TargetImageSize(height: 1024);
            },
          );
          final ui.FrameInfo frame;
          try {
            frame = await codec.getNextFrame();
          } finally {
            codec.dispose();
          }
          if (!mounted || !board.strokes.any((s) => s.text == id)) {
            frame.image.dispose();
          } else {
            setState(() => _images[id] = frame.image);
          }
        } catch (_) {
          if (mounted) {
            setState(() {
              _failed.add(id);
              message = 'Chưa tải được ảnh. Nhấn tải lại để thử lại.';
            });
          }
        } finally {
          _loading.remove(id);
        }
      });
    }
  }

  Future<void> _picture() async {
    final files = _pictures.toList();
    if (files.isEmpty) {
      setState(
        () => message =
            'Hãy gửi ảnh PNG hoặc JPEG tối đa 512 KB vào Tệp của phòng trước.',
      );
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in files)
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: Text(f.originalName),
                onTap: () => Navigator.pop(context, f.id.toString()),
              ),
          ],
        ),
      ),
    );
    if (!mounted || id == null || !canEdit) return;
    await board.add(
      BoardStroke.local(
        'IMAGE',
        const [Offset(.25, .2), Offset(.75, .8)],
        color,
        width,
        text: id,
      ),
    );
  }

  void _closeEditor() {
    _cancel();
    setState(() => _editing = null);
  }

  void _saveText(BoardStroke item) {
    if (!canEdit) return;
    final target = _textTarget;
    _closeEditor();
    if (target == null) {
      unawaited(board.add(item));
    } else if (target.text != item.text ||
        target.points.first != item.points.first) {
      unawaited(board.edit(target, item.text, item.points.first));
    }
  }

  void _finishText(Offset start, BoardStroke? moved) {
    final target = _textTarget;
    if (target != null && !board.owns(target)) {
      _cancel();
      setState(
        () => message = 'Chỉ chủ phòng hoặc người viết có thể sửa chữ này.',
      );
      return;
    }
    if (moved != null) {
      _saveText(moved);
      return;
    }
    _start = null;
    setState(() {
      _editing = target ?? BoardStroke.local('TEXT', [start], color, _textSize);
    });
  }

  Future<void> _permissions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: board,
        builder: (_, _) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              SwitchListTile(
                title: const Text('Mọi người được vẽ'),
                subtitle: const Text('Áp dụng cho bảng và màn hình chia sẻ'),
                value: board.open,
                onChanged: board.busy || !board.host
                    ? null
                    : (v) => board.permission(v),
              ),
              if (!board.open)
                for (final p in board.room!.otherParticipants)
                  SwitchListTile(
                    title: Text(p.displayName),
                    value: board.editors.contains(p.participantId),
                    onChanged: board.busy || !board.host
                        ? null
                        : (v) => board.permission(v, target: p.participantId),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa toàn bộ nét vẽ?'),
        content: Text(
          board.screen
              ? 'Xóa chú thích trên màn hình của mọi người.'
              : 'Xóa nội dung bảng của mọi người.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true && board.host) {
      await board.remove(clear: true);
    }
  }

  Future<void> _export() async {
    try {
      // Export the entire shared sheet, excluding local guides and controls.
      final view = _viewport.currentContext!.findRenderObject() as RenderBox;
      final origin = view.localToGlobal(Offset.zero) & view.size;
      final image = await BoardPainter(board.strokes, _images).exportImage();
      final ByteData? bytes;
      try {
        bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted || bytes == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: ['bang-trang.png'],
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => message = 'Không thể xuất ảnh bảng.');
    }
  }

  void _begin(Offset point, Size size) {
    if (!_canStart) return;
    board.pointAt(point, laser: tool == 'LASER');
    if (message != null) setState(() => message = null);
    area = size;
    _start = point;
    if (tool == 'LASER') return;
    if (tool == 'SELECT') {
      final previous = _selected;
      _resizing = false;
      if (previous != null &&
          previous.kind == 'IMAGE' &&
          board.owns(previous)) {
        final d = previous.points.last - point;
        _resizing =
            Offset(d.dx * size.width, d.dy * size.height).distance <= 22;
      }
      final hit = _resizing
          ? previous
          : BoardPainter.hit(board.strokes, point, area);
      setState(() => _selected = hit);
      if (hit == null) return;
      if (!board.owns(hit)) {
        setState(() => message = 'Chỉ chủ phòng hoặc người tạo có thể sửa.');
      } else if (hit.kind == 'TEXT') {
        _textTarget = hit;
      } else if (hit.kind == 'IMAGE') {
        _imageOrigin = hit.points.first;
        _draft.value = hit;
      } else {
        setState(() => message = 'Chỉ có thể di chuyển chữ và ảnh.');
      }
      return;
    }
    if (tool == 'TEXT') {
      if (!board.screen) {
        _textTarget = BoardPainter.hit(
          board.strokes.where((s) => s.kind == 'TEXT'),
          point,
          size,
        );
      }
      return;
    }
    if (tool == 'ERASE') return;
    if (tool == 'IMAGE') {
      final hit = BoardPainter.hit(board.strokes, point, area);
      if (hit != null && hit.kind == 'IMAGE' && board.owns(hit)) {
        _imageOrigin = hit.points.first;
        _draft.value = hit;
      }
      return;
    }
    _draft.value = BoardStroke.local(
      tool == 'RUBBER' ? 'PEN' : tool,
      [point],
      color,
      tool == 'RUBBER' ? eraserWidth : width,
      eraser: tool == 'RUBBER',
      fill: fill && (tool == 'RECT' || tool == 'ELLIPSE'),
    );
  }

  void _move(Offset point) {
    if (_start == null) return;
    board.pointAt(point, laser: tool == 'LASER');
    if (tool == 'TEXT' || _textTarget != null) {
      final target = _textTarget;
      if (target == null || !board.owns(target)) return;
      final delta = point - _start!;
      // Small finger movements during a tap should open the editor.
      if (_draft.value == null &&
          Offset(delta.dx * area.width, delta.dy * area.height).distance < 8) {
        return;
      }
      final origin = BoardPainter.textOrigin(
        target,
        target.points.first + delta,
        area.aspectRatio,
      );
      _draft.value = target.copy(points: [origin]);
      return;
    }
    final item = _draft.value;
    if (item == null) return;
    if (item.kind == 'IMAGE') {
      if (_resizing) {
        final a = item.points.first;
        _draft.value = item.copy(
          points: [
            a,
            Offset(
              point.dx.clamp((a.dx + .02).clamp(0.0, 1.0), 1.0),
              point.dy.clamp((a.dy + .02).clamp(0.0, 1.0), 1.0),
            ),
          ],
        );
        return;
      }
      final extent = item.points.last - item.points.first;
      final origin = _imageOrigin + (point - _start!);
      final a = Offset(
        origin.dx.clamp(0.0, 1 - extent.dx),
        origin.dy.clamp(0.0, 1 - extent.dy),
      );
      _draft.value = item.copy(points: [a, a + extent]);
    } else if (item.kind == 'PEN') {
      final d = point - item.points.last;
      if (item.points.length < 2000 &&
          Offset(d.dx * area.width, d.dy * area.height).distance >= .65) {
        item.points.add(point);
        _draft.value = item.copy();
      }
    } else {
      _draft.value = item.copy(points: [item.points.first, point]);
    }
  }

  void _cancel() {
    _resizing = false;
    _draft.value = null;
    _start = null;
    _textTarget = null;
  }

  void _end(Offset point) {
    final start = _start;
    if (start == null) return;
    _move(point);
    final item = _draft.value;
    // Wait for release so a second finger can still cancel a text gesture.
    if (_canStart && (tool == 'TEXT' || _textTarget != null)) {
      _finishText(start, item);
      return;
    }
    _cancel();
    if (!_canStart) return;
    if (tool == 'ERASE') {
      final hit = BoardPainter.hit(board.strokes, start, area);
      if (hit != null) {
        if (board.owns(hit)) {
          unawaited(board.remove(id: hit.id));
        } else {
          setState(
            () => message = 'Chỉ chủ phòng hoặc người vẽ có thể xóa nét này.',
          );
        }
      }
      return;
    }
    if (item == null) return;
    if (item.kind == 'IMAGE') {
      if (start == point) return;
      final delta = item.points.last - item.points.first;
      unawaited(
        board.edit(
          item,
          item.text,
          item.points.first,
          size: Size(delta.dx, delta.dy),
        ),
      );
    } else if (item.kind == 'PEN' || item.points.first != item.points.last) {
      unawaited(board.add(item));
    }
  }

  Widget _surface() {
    final renderer = _renderer;
    final ratio =
        renderer?.value.aspectRatio ?? MediaQuery.sizeOf(context).aspectRatio;
    final items = board.strokes.toList();
    final editing = _editing;
    return BoardViewport(
      key: _viewport,
      aspect: board.screen && ratio > 0 ? ratio : 16 / 9,
      startFitted: board.screen,
      showGrid: !board.screen,
      pan: editing != null || tool == 'PAN' || !board.canDraw,
      overlayBuilder: (sheet) => Stack(
        fit: StackFit.expand,
        children: [
          if (!board.screen) BoardPointers(board.presence, sheet),
          if (_selected != null && editing == null)
            IgnorePointer(
              child: ValueListenableBuilder<BoardStroke?>(
                valueListenable: _draft,
                builder: (_, moving, _) {
                  final selected = moving ?? _selected!;
                  final bounds = BoardPainter.bounds(
                    selected,
                    sheet.size,
                  ).shift(sheet.topLeft);
                  return Stack(
                    children: [
                      Positioned.fromRect(
                        rect: bounds.inflate(3),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: AppColors.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      if (selected.kind == 'IMAGE' && board.owns(selected))
                        Positioned(
                          left: bounds.right - 13,
                          top: bounds.bottom - 13,
                          child: const CircleAvatar(
                            radius: 13,
                            backgroundColor: AppColors.primary,
                            child: Icon(
                              Icons.open_in_full,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          if (editing != null)
            BoardTextEditor(
              key: ValueKey(editing.id),
              sheet: sheet,
              initial: editing,
              onPreview: (item) => _draft.value = item,
              onSave: _saveText,
              onCancel: _closeEditor,
            ),
        ],
      ),
      onStart: _begin,
      onMove: _move,
      onEnd: _end,
      onCancel: _cancel,
      onZoom: (value) => _zoom.value = value,
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (board.screen) const ColoredBox(color: Color(0xff18332e)),
            if (renderer != null)
              RTCVideoView(
                renderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
              ),
            ValueListenableBuilder<BoardStroke?>(
              valueListenable: _draft,
              child: RepaintBoundary(
                child: CustomPaint(painter: BoardPainter(items, _images)),
              ),
              builder: (_, draft, saved) {
                if (draft == null) return saved!;
                // A clear blend needs the ink layer. Moved items keep their z-order.
                if (draft.eraser ||
                    draft.kind == 'IMAGE' ||
                    _textTarget != null) {
                  return CustomPaint(
                    painter: BoardPainter([
                      for (final item in items)
                        item.id == draft.id ? draft : item,
                      if (draft.eraser) draft,
                    ], _images),
                  );
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    saved!,
                    CustomPaint(painter: BoardPainter([draft], _images)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _choose(String next) {
    _cancel();
    setState(() {
      tool = next;
      _selected = null;
      _paletteOpen = next == 'PEN';
      message = null;
    });
    if (next == 'IMAGE') unawaited(_picture());
  }

  Future<void> _choices(List<String> keys) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final k in keys)
              ListTile(
                leading: Icon(tools[k]!.$1),
                title: Text(tools[k]!.$2),
                selected: k == tool,
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) _choose(choice);
  }

  Future<void> _style() async {
    final rubber = tool == 'RUBBER';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (_, refresh) {
          void update(VoidCallback change) {
            if (mounted) setState(change);
            refresh(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    rubber ? 'Độ rộng tẩy' : 'Màu và độ dày',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  if (!rubber)
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        for (final c in [...BoardPalette.colors, Colors.white])
                          IconButton(
                            tooltip: BoardPalette.label(c),
                            onPressed: () => update(() => color = c),
                            icon: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.grey),
                              ),
                              child: color == c
                                  ? Icon(
                                      Icons.check,
                                      size: 18,
                                      color: c == Colors.white
                                          ? Colors.black
                                          : Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  if (tool == 'TEXT')
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final n in [16, 24, 32, 48, 64])
                          ChoiceChip(
                            label: Text('$n px'),
                            selected: n == _textSize,
                            onSelected: (_) => update(() => _textSize = n),
                          ),
                      ],
                    )
                  else
                    Wrap(
                      spacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final n
                            in rubber ? [5, 10, 20, 40] : [2, 5, 10, 20])
                          ChoiceChip(
                            label: Text('$n px'),
                            selected: n == (rubber ? eraserWidth : width),
                            onSelected: (_) => update(() {
                              if (rubber) {
                                eraserWidth = n;
                              } else {
                                width = n;
                              }
                            }),
                          ),
                      ],
                    ),
                  if (tool == 'RECT' || tool == 'ELLIPSE')
                    SwitchListTile(
                      title: const Text('Tô màu'),
                      value: fill,
                      onChanged: (v) => update(() => fill = v),
                    ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Xong'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _drawingTools(bool landscape) {
    const shapes = ['LINE', 'ARROW', 'RECT', 'ELLIPSE'];
    Widget button(
      String key, {
      String? title,
      VoidCallback? tap,
      Widget? icon,
    }) {
      final selected = key == tool;
      final showInk =
          selected &&
          _showStyle &&
          tool != 'RUBBER' &&
          (landscape || !_paletteOpen || tool != 'PEN');
      return IconButton(
        tooltip: title ?? tools[key]!.$2,
        isSelected: selected,
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          backgroundColor: selected ? AppColors.primary : Colors.transparent,
          foregroundColor: selected
              ? Colors.white
              : AppColors.of(context).textPrimary,
          padding: EdgeInsets.zero,
          iconSize: 24,
        ),
        onPressed: tap ?? () => _choose(key),
        icon: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            icon ?? Icon(tools[key]!.$1),
            if (showInk)
              Positioned(
                bottom: -10,
                right: -10,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return [
      button(
        ['SELECT', 'LASER'].contains(tool) ? tool : 'PAN',
        tap: () => _choose('PAN'),
      ),
      button(
        'PEN',
        tap: () {
          if (tool != 'PEN') {
            _choose('PEN');
          } else if (landscape) {
            _style();
          } else {
            setState(() => _paletteOpen = !_paletteOpen);
          }
        },
      ),
      button(
        shapes.contains(tool) ? tool : 'RECT',
        title: 'Hình học',
        icon: shapes.contains(tool)
            ? null
            : const Icon(Icons.category_outlined),
        tap: () => _choices(shapes),
      ),
      button('TEXT'),
      if (!board.screen && board.room != null) button('IMAGE'),
      button(
        tool == 'RUBBER' ? 'RUBBER' : 'ERASE',
        title: 'Tẩy',
        icon: const BoardEraserIcon(),
        tap: () => _choices(['ERASE', 'RUBBER']),
      ),
    ];
  }

  bool get _showStyle =>
      board.canDraw &&
      !['PAN', 'IMAGE', 'ERASE', 'LASER', 'SELECT'].contains(tool);

  Widget _zoomMenu() => BoardPanel(
    radius: 24,
    child: PopupMenuButton<String>(
      tooltip: 'Thu phóng',
      position: PopupMenuPosition.under,
      onSelected: (action) {
        switch (action) {
          case 'fit':
            _viewport.currentState?.fit();
          case 'fill':
            _viewport.currentState?.fit(fill: true);
          case 'full':
            setState(() => _full = true);
        }
      },
      itemBuilder: (_) => [
        for (final (id, icon, label) in const [
          ('fit', Icons.fit_screen_outlined, 'Vừa bảng'),
          ('fill', Icons.zoom_out_map, 'Lấp đầy'),
          ('full', Icons.fullscreen, 'Toàn màn hình'),
        ])
          PopupMenuItem(
            value: id,
            child: Row(
              children: [Icon(icon), const SizedBox(width: 12), Text(label)],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.fullscreen, size: 22),
            const SizedBox(width: 6),
            ValueListenableBuilder<int>(
              valueListenable: _zoom,
              builder: (_, percent, _) => Text(
                '$percent%',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: AppColors.of(context).textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    ),
  );

  Widget _moreMenu() => PopupMenuButton<String>(
    tooltip: 'Tùy chọn bảng',
    onSelected: (action) {
      switch (action) {
        case 'SELECT':
        case 'LASER':
          _choose(action);
        case 'style':
          _style();
        case 'permissions':
          _permissions();
        case 'export':
          _export();
        case 'reload':
          setState(() {
            message = null;
            _failed.clear();
          });
          board.reload();
        case 'clear':
          _clear();
      }
    },
    itemBuilder: (_) => [
      if (board.canDraw && !board.screen)
        for (final key in ['SELECT', 'LASER'])
          PopupMenuItem(value: key, child: Text(tools[key]!.$2)),
      if (_showStyle)
        PopupMenuItem(
          value: 'style',
          child: Text(
            tool == 'RUBBER'
                ? 'Độ rộng tẩy'
                : tool == 'TEXT'
                ? 'Màu và cỡ chữ'
                : 'Màu và độ dày',
          ),
        ),
      if (board.host && board.room != null)
        const PopupMenuItem(value: 'permissions', child: Text('Quyền vẽ')),
      if (!board.screen)
        PopupMenuItem(
          value: 'export',
          enabled: !board.loading && _loading.isEmpty,
          child: const Text('Xuất ảnh PNG'),
        ),
      if (board.room != null)
        PopupMenuItem(
          value: 'reload',
          enabled: !board.loading && !board.busy,
          child: const Text('Tải lại'),
        ),
      if (board.host)
        PopupMenuItem(
          value: 'clear',
          enabled: canEdit && board.strokes.isNotEmpty,
          child: const Text('Xóa tất cả'),
        ),
    ],
  );

  String? get _notice {
    if (!board.connected) return 'Đang chờ kết nối lại…';
    if (board.error != null || message != null) return board.error ?? message;
    if (board.loading) return 'Đang tải…';
    if (!board.canDraw) return 'Chỉ xem · Kéo để di chuyển';
    if (board.screen && _renderer == null) return 'Lớp chú thích';
    if (tool == 'IMAGE') return 'Kéo để di chuyển ảnh';
    return null;
  }

  Widget _tools(bool landscape) {
    final bar = BoardToolbar(
      landscape: landscape,
      tools: _drawingTools(landscape),
    );
    if (landscape) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tool == 'PEN' && _paletteOpen) ...[
          BoardPalette(
            color: color,
            width: width,
            onColor: (c) => setState(() => color = c),
            onWidth: (n) => setState(() => width = n),
          ),
          const SizedBox(height: 10),
        ],
        bar,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final colors = AppColors.of(context);
    final editing = _editing != null;
    final notice = _full || editing ? null : _notice;
    return PopScope(
      canPop: !_full && !editing,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (editing) {
          _closeEditor();
        } else if (_full) {
          setState(() => _full = false);
        }
      },
      child: Scaffold(
        backgroundColor: board.screen ? colors.surfaceMuted : Colors.white,
        appBar: _full
            ? null
            : AppBar(
                leading: editing
                    ? CloseButton(onPressed: _closeEditor)
                    : const CloseButton(),
                leadingWidth: 52,
                titleSpacing: 4,
                toolbarHeight: landscape ? 48 : 56,
                backgroundColor: colors.surface,
                foregroundColor: colors.textPrimary,
                shape: Border(bottom: BorderSide(color: colors.border)),
                title: Text(
                  board.screen ? 'Chú thích màn hình' : 'Bảng trắng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                actions: [
                  if (!editing && board.canDraw) ...[
                    IconButton(
                      tooltip: 'Hoàn tác',
                      onPressed: board.canUndo ? () => board.remove() : null,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: 'Làm lại',
                      onPressed: board.canRedo ? board.redo : null,
                      icon: const Icon(Icons.redo),
                    ),
                  ],
                  if (!editing) _moreMenu(),
                ],
              ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (!board.screen) ColoredBox(color: colors.surfaceMuted),
              if (_renderer == null)
                _surface()
              else
                ListenableBuilder(
                  listenable: _renderer!,
                  builder: (_, _) => _surface(),
                ),
              if (!_full && !editing && board.canDraw)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Align(
                    alignment: landscape
                        ? Alignment.centerLeft
                        : Alignment.bottomCenter,
                    child: _tools(landscape),
                  ),
                ),
              if (notice != null)
                Positioned(
                  top: 68,
                  left: landscape && board.canDraw ? 124 : 12,
                  right: 12,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: IgnorePointer(
                      child: BoardPanel(
                        radius: 14,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Text(
                            notice,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (!editing)
                Positioned(
                  right: 12,
                  top: 12,
                  child: _full
                      ? IconButton.filledTonal(
                          tooltip: 'Thoát toàn màn hình',
                          onPressed: () => setState(() => _full = false),
                          icon: const Icon(Icons.fullscreen_exit),
                        )
                      : _zoomMenu(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
