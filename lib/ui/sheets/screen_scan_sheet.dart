import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controller/media_controller.dart';

Uri? scanLink(String raw) {
  try {
    return _parseLink(raw);
  } on FormatException {
    return null;
  }
}

Uri? _parseLink(String raw) {
  if (raw.isEmpty || RegExp(r'[\s\x00-\x1f\x7f\\]').hasMatch(raw)) return null;
  final uri = Uri.tryParse(raw.startsWith('www.') ? 'https://$raw' : raw);
  if (uri == null ||
      !['https', 'http'].contains(uri.scheme) ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@') ||
      !RegExp(
        r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$',
        caseSensitive: false,
      ).hasMatch(uri.host) ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
    return null;
  }
  return uri;
}

class ScanButton extends StatelessWidget {
  const ScanButton(this.media, {super.key});
  final MediaController media;
  @override
  Widget build(BuildContext context) => !Platform.isAndroid
      ? const SizedBox.shrink()
      : IconButton.filled(
          tooltip: 'Quét nội dung',
          icon: const Icon(Icons.document_scanner_outlined),
          onPressed: media.scanSource == null
              ? null
              : () {
                  final source = media.scanSource;
                  if (source == null) return;
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => _ScanSheet(media, source),
                  );
                },
        );
}

typedef ScanSource = ({
  String room,
  String owner,
  String id,
  String peer,
  String publication,
});

class _ScanSheet extends StatefulWidget {
  const _ScanSheet(this.media, this.source);
  final MediaController media;
  final ScanSource source;
  @override
  State<_ScanSheet> createState() => _ScanSheetState();
}

class _ScanSheetState extends State<_ScanSheet> with WidgetsBindingObserver {
  static const _channel = MethodChannel('mmr/screen_reader');
  final _content = TextEditingController();
  Uint8List? _frame;
  ui.Image? _image;
  double _aspect = 16 / 9;
  bool _busy = false, _closing = false, _cropMode = false;
  bool? _qr;
  int _serial = 0, _index = 0;
  List<Map> _hits = [];
  Rect? _crop;
  Offset _start = Offset.zero;
  String? _hint;
  Uri? _confirm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.media.addListener(_check);
    widget.media.roomSession?.addListener(_check);
    _freeze();
  }

  void _check() {
    if (widget.media.scanSource != widget.source) _close();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _close();
  }

  void _clear() {
    _hits = [];
    _content.clear();
    _index = 0;
    _hint = null;
    _confirm = null;
  }

  void _invalidate() {
    if (_closing) return;
    _closing = true;
    _serial++;
    _frame = null;
    _image?.dispose();
    _image = null;
    _hits = [];
    _confirm = null;
    unawaited(_channel.invokeMethod<void>('close').catchError((_) {}));
  }

  void _close() {
    if (_closing || !mounted) return;
    _invalidate();
    final route = ModalRoute.of(context);
    scheduleMicrotask(() {
      if (mounted && route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    });
  }

  @override
  void dispose() {
    widget.media.removeListener(_check);
    widget.media.roomSession?.removeListener(_check);
    WidgetsBinding.instance.removeObserver(this);
    _invalidate();
    _content.dispose();
    super.dispose();
  }

  bool _valid(int serial) =>
      mounted &&
      !_closing &&
      serial == _serial &&
      widget.media.scanSource == widget.source;

  Future<void> _freeze() async {
    if (_busy || _closing) return;
    final serial = ++_serial;
    setState(() {
      _busy = true;
      _frame = null;
      _image?.dispose();
      _image = null;
      _cropMode = false;
      _crop = null;
      _clear();
    });
    try {
      final src = widget.source;
      final data = await _channel.invokeMethod<Uint8List>('freeze', {
        'id': src.id,
        'peer': src.peer,
      });
      if (!_valid(serial)) return;
      final codec = await ui.instantiateImageCodec(data!);
      try {
        final image = (await codec.getNextFrame()).image;
        if (!_valid(serial)) {
          image.dispose();
          return;
        }
        _aspect = image.width / image.height;
        _image = image;
      } finally {
        codec.dispose();
      }
      setState(() {
        _frame = data;
        _busy = false;
      });
      if (_qr != null) await _read(_qr!);
    } catch (_) {
      if (_valid(serial)) {
        setState(() {
          _hint = 'Chưa lấy được hình. Hãy thử lại khi màn hình đang phát.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _read(bool qr) async {
    if (_busy || _frame == null || _closing) return;
    final serial = ++_serial;
    final crop = _crop;
    setState(() {
      _busy = true;
      _cropMode = false;
      _qr = qr;
      _clear();
    });
    try {
      final results = await _channel.invokeListMethod<dynamic>('recognize', {
        'bytes': _frame,
        'qr': qr,
        if (crop != null)
          'crop': [crop.left, crop.top, crop.right, crop.bottom],
      });
      if (!_valid(serial)) return;
      _hits = results!
          .whereType<Map>()
          .where((e) => e['value'] is String)
          .toList();
      if (_hits.isEmpty) {
        _hint = 'Không tìm thấy nội dung. Thử chọn vùng hoặc quét lại.';
      } else if (!qr) {
        final boxes = _hits.map((e) => e['box']).whereType<List>();
        final margin = boxes.isEmpty
            ? 0.0
            : boxes.map((b) => b[0] as double).reduce((a, b) => a < b ? a : b);
        _content.text = _hits
            .map((e) {
              final box = e['box'];
              final indent = box is List
                  ? (((box[0] as double) - margin) * 60).round().clamp(0, 30)
                  : 0;
              return ' ' * indent + (e['value'] as String);
            })
            .join('\n');
      } else {
        _index = -1;
        _hint = 'Chọn mã QR để xem nội dung.';
      }
    } catch (_) {
      if (_valid(serial)) _hint = 'Không đọc được ảnh. Hãy thử chọn vùng khác.';
    } finally {
      if (_valid(serial)) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted && !_closing) setState(() => _hint = 'Đã sao chép.');
  }

  void _select(int index) => setState(() {
    _index = index;
    _hint = null;
    _confirm = null;
    _content.text = _hits[index]['value'];
  });

  Widget _preview() => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 240),
    child: AspectRatio(
      aspectRatio: _aspect,
      child: LayoutBuilder(
        builder: (_, c) {
          Offset unit(Offset p) => Offset(
            (p.dx / c.maxWidth).clamp(0.0, 1.0),
            (p.dy / c.maxHeight).clamp(0.0, 1.0),
          );
          final rect = _crop ?? const Rect.fromLTWH(0, 0, 1, 1);
          return GestureDetector(
            onPanStart: !_cropMode
                ? null
                : (d) => _start = unit(d.localPosition),
            onPanUpdate: !_cropMode
                ? null
                : (d) {
                    final next = Rect.fromPoints(_start, unit(d.localPosition));
                    if (next.width > .03 && next.height > .03) {
                      setState(() => _crop = next);
                    }
                  },
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(image: _image, fit: BoxFit.contain),
                if (_crop != null)
                  Positioned.fromRect(
                    rect: Rect.fromLTRB(
                      rect.left * c.maxWidth,
                      rect.top * c.maxHeight,
                      rect.right * c.maxWidth,
                      rect.bottom * c.maxHeight,
                    ),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.tealAccent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_qr == true && !_cropMode)
                  for (final (i, hit) in _hits.indexed)
                    if (hit['box'] case final List box)
                      Positioned(
                        left: ((rect.left + rect.width * box[0]) * c.maxWidth)
                            .clamp(
                              0.0,
                              (c.maxWidth - 28).clamp(0.0, c.maxWidth),
                            ),
                        top: ((rect.top + rect.height * box[1]) * c.maxHeight)
                            .clamp(
                              0.0,
                              (c.maxHeight - 28).clamp(0.0, c.maxHeight),
                            ),
                        child: GestureDetector(
                          onTap: () => _select(i),
                          child: CircleAvatar(
                            radius: 14,
                            backgroundColor: i == _index
                                ? Colors.teal
                                : Colors.black87,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final values = RegExp(
      r'https?://[^\s<>"]+|www\.[^\s<>"]+|[\w.+-]+@[\w.-]+\.[A-Za-z]+|\b(?:\d{1,3}\.){3}\d{1,3}:\d+|\+?\d[\d .-]{7,}\d|MMR-[A-Z0-9-]+|(?:mã lớp|mã phòng)\s*[:#]?\s*[\w-]+',
      caseSensitive: false,
    ).allMatches(_content.text).map((m) => m[0]!).toSet();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 12,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Quét nội dung',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: _close,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (_frame != null) Center(child: _preview()),
            if (_busy) const LinearProgressIndicator(),
            if (_hint != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_hint!),
              ),
            if (_cropMode)
              const Text('Kéo trên ảnh để chọn vùng, sau đó chọn cách quét.'),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (_frame != null) ...[
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _read(true),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Quét mã QR'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _read(false),
                    icon: const Icon(Icons.text_snippet_outlined),
                    label: const Text('Nhận diện văn bản'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _cropMode = !_cropMode;
                            _crop = null;
                            _clear();
                          }),
                    child: Text(_cropMode ? 'Bỏ chọn vùng' : 'Chọn vùng'),
                  ),
                ],
                TextButton(
                  onPressed: _busy ? null : _freeze,
                  child: const Text('Quét lại'),
                ),
              ],
            ),
            if (_hits.isNotEmpty) ...[
              if (_qr == true)
                Wrap(
                  spacing: 6,
                  children: [
                    for (final (i, _) in _hits.indexed)
                      ChoiceChip(
                        label: Text('QR ${i + 1}'),
                        selected: _index == i,
                        onSelected: (_) => _select(i),
                      ),
                  ],
                ),
              if (_index >= 0)
                TextField(
                  controller: _content,
                  maxLines: 6,
                  minLines: 1,
                  readOnly: _qr == true,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                  onChanged: (_) => setState(() => _confirm = null),
                ),
              if (_index >= 0)
                TextButton.icon(
                  onPressed: () => _copy(_content.text),
                  icon: const Icon(Icons.copy),
                  label: const Text('Sao chép nội dung'),
                ),
              for (final value in values.take(30))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(value),
                  trailing: IconButton(
                    tooltip: 'Sao chép',
                    onPressed: () => _copy(value),
                    icon: const Icon(Icons.copy_outlined),
                  ),
                  onTap: scanLink(value) == null
                      ? null
                      : () => setState(() => _confirm = scanLink(value)),
                ),
              if (_confirm case final uri?) ...[
                Text('Mở liên kết này trong trình duyệt?\n$uri'),
                FilledButton(
                  onPressed: () async {
                    if (scanLink(uri.toString()) != uri) return;
                    try {
                      await _channel.invokeMethod<void>('open', uri.toString());
                    } catch (_) {
                      if (mounted && !_closing) {
                        setState(() => _hint = 'Không mở được liên kết.');
                      }
                    }
                  },
                  child: const Text('Mở liên kết'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
