import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AudioCheck extends StatefulWidget {
  const AudioCheck({super.key, required this.trackId});
  final String? trackId;
  @override
  State<AudioCheck> createState() => _AudioCheckState();
}

class _AudioCheckState extends State<AudioCheck> {
  static const _bridge = MethodChannel('mmr/device_checks');
  Timer? _timer;
  double? _level;
  bool _busy = false;
  bool _unavailable = false;

  void _failed(String? id) {
    if (mounted && id != null && widget.trackId == id) {
      setState(() {
        _level = null;
        _unavailable = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(AudioCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId) _watch();
  }

  Future<void> _watch() async {
    _timer?.cancel();
    _level = null;
    _unavailable = false;
    final id = widget.trackId;
    try {
      if (id == null) {
        await _bridge.invokeMethod<void>('stop');
        return;
      }
      final live = await _bridge.invokeMethod<bool>('watch', id);
      if (!mounted || widget.trackId != id) return;
      if (live != true) return _failed(id);
      _timer = Timer.periodic(const Duration(milliseconds: 125), (timer) async {
        if (_busy) return;
        _busy = true;
        try {
          final peak = await _bridge.invokeMethod<int>('level') ?? 0;
          if (mounted && timer.isActive) {
            setState(() => _level = math.sqrt(peak.clamp(0, 32768) / 32768));
          }
        } catch (_) {
          if (timer.isActive) _failed(id);
          timer.cancel();
        } finally {
          _busy = false;
        }
      });
    } on PlatformException {
      _failed(id);
    } on MissingPluginException {
      _failed(id);
    }
  }

  Future<void> _tone() async {
    try {
      if (await _bridge.invokeMethod<bool>('tone') == true) return;
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Không phát được âm thử.')));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (widget.trackId != null) {
      unawaited(_bridge.invokeMethod<void>('stop').catchError((_) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _level == null
            ? Text(
                widget.trackId == null
                    ? 'Bật micro để thử'
                    : _unavailable
                    ? 'Không đo được mức âm'
                    : 'Đang kiểm tra micro…',
                style: Theme.of(context).textTheme.bodySmall,
              )
            : LinearProgressIndicator(
                value: _level,
                semanticsLabel: 'Mức âm micro',
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
      ),
      const SizedBox(width: 12),
      TextButton.icon(
        onPressed: _tone,
        icon: const Icon(Icons.volume_up_outlined),
        label: const Text('Thử loa'),
      ),
    ],
  );
}
