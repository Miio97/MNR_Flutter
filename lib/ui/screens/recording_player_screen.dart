import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../model/recording.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Màn hình phát lại tệp video MP4 thực tế.
///
/// Độc lập hoàn toàn với microphone, camera và đường truyền âm thanh của cuộc họp.
class RecordingPlayerScreen extends StatefulWidget {
  const RecordingPlayerScreen({
    super.key,
    required this.recording,
    this.autoPlay = true,
    this.onShare,
    this.onMetadataResolved,
    this.onPlaybackError,
    this.controllerBuilder,
  });

  final RecordingModel recording;
  final bool autoPlay;
  final Future<void> Function(BuildContext context)? onShare;
  final void Function(Duration duration, int width, int height)?
  onMetadataResolved;
  final VoidCallback? onPlaybackError;
  final VideoPlayerController Function(File file)? controllerBuilder;

  @override
  State<RecordingPlayerScreen> createState() => _RecordingPlayerScreenState();
}

class _RecordingPlayerScreenState extends State<RecordingPlayerScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _initializing = true;
  bool _isMuted = false;
  bool _isFullscreen = false;
  bool _controlsVisible = true;
  bool _reportedError = false;
  double? _dragMs;
  String? _errorText;
  final _marks = <int>{};
  bool _openingMarks = false;

  Future<void> _showMarks() async {
    final player = _controller;
    if (_openingMarks || player == null || !player.value.isInitialized) return;
    _openingMarks = true;
    final recording = widget.recording;
    final key = 'recording.marks.${recording.ownerId}.${recording.id}';
    final duration = player.value.duration.inMilliseconds;
    final position = player.value.position.inMilliseconds.clamp(0, duration);
    SharedPreferences? prefs;
    try {
      if (!recording.isExternal) {
        try {
          prefs = await SharedPreferences.getInstance();
          _marks.addAll(
            (prefs.getStringList(key) ?? const <String>[])
                .map(int.tryParse)
                .whereType<int>()
                .where((n) => n >= 0 && n <= duration),
          );
        } catch (_) {
          prefs = null;
        }
      }
      if (!mounted) return;
      final target = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            final items = _marks.toList()..sort();
            String clock(int n) =>
                _PlayerControlsBar._clock(Duration(milliseconds: n));
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    title: const Text('Mốc thời gian'),
                    subtitle: Text(
                      prefs == null
                          ? 'Chỉ lưu trong lần xem này'
                          : 'Lưu trên thiết bị này',
                    ),
                  ),
                  ListTile(
                    enabled: !_marks.contains(position),
                    leading: const Icon(Icons.bookmark_add_outlined),
                    title: Text('Thêm mốc tại ${clock(position)}'),
                    onTap: () => update(() => _marks.add(position)),
                  ),
                  for (final n in items)
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(clock(n)),
                      trailing: IconButton(
                        tooltip: 'Xóa mốc',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => update(() => _marks.remove(n)),
                      ),
                      onTap: () => Navigator.pop(ctx, n),
                    ),
                ],
              ),
            );
          },
        ),
      );
      if (prefs != null) {
        try {
          final saved = _marks.isEmpty
              ? await prefs.remove(key)
              : await prefs.setStringList(
                  key,
                  _marks.map((n) => '$n').toList(),
                );
          if (!saved) throw StateError('marks');
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Không lưu được mốc thời gian.')),
            );
          }
        }
      }
      if (mounted && target != null) {
        await _seekToMilliseconds(target.toDouble());
      }
    } finally {
      _openingMarks = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializePlayer());
  }

  Future<void> _initializePlayer() async {
    final file = File(widget.recording.filePath);
    var exists = false;
    try {
      exists = file.existsSync();
    } catch (_) {
      exists = false;
    }

    if (!exists) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _errorText = 'File đã bị di chuyển hoặc không còn tồn tại.';
      });
      return;
    }

    final controller =
        widget.controllerBuilder?.call(file) ??
        VideoPlayerController.file(
          file,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
        );
    _controller = controller;
    controller.addListener(_handleControllerUpdate);

    try {
      await controller.initialize();
      if (!mounted) return;

      final value = controller.value;
      if (value.hasError) {
        _failPlayback('Video bị lỗi hoặc không được hỗ trợ.');
        return;
      }

      widget.onMetadataResolved?.call(
        value.duration,
        value.size.width.round(),
        value.size.height.round(),
      );

      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      if (widget.autoPlay && mounted) {
        await controller.play();
      }
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _errorText = null;
      });
    } catch (_) {
      if (!mounted) return;
      _failPlayback('Video bị lỗi hoặc không được hỗ trợ.');
    }
  }

  void _handleControllerUpdate() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    if (value.hasError && _errorText == null) {
      _failPlayback('Video bị lỗi hoặc không được hỗ trợ.');
    }
  }

  void _failPlayback(String message) {
    if (!_reportedError) {
      _reportedError = true;
      widget.onPlaybackError?.call();
    }
    setState(() {
      _initializing = false;
      _errorText = message;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      final controller = _controller;
      if (controller != null &&
          controller.value.isInitialized &&
          controller.value.isPlaying) {
        unawaited(controller.pause());
      }
    }
  }

  Future<void> _togglePlayPause() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _errorText != null) {
      return;
    }
    final value = controller.value;
    if (value.isPlaying) {
      await controller.pause();
    } else {
      // Nếu đã phát tới cuối tệp thì tua về đầu trước khi phát lại.
      if (value.duration > Duration.zero &&
          value.position >=
              value.duration - const Duration(milliseconds: 150)) {
        await controller.seekTo(Duration.zero);
      }
      await controller.play();
    }
  }

  Future<void> _seekRelative(Duration offset) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final duration = controller.value.duration;
    final target = controller.value.position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    await controller.seekTo(clamped);
  }

  Future<void> _seekToMilliseconds(double milliseconds) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final duration = controller.value.duration;
    final raw = Duration(milliseconds: milliseconds.round());
    final clamped = raw < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && raw > duration ? duration : raw);
    await controller.seekTo(clamped);
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    if (controller != null && controller.value.isInitialized) {
      await controller.setVolume(nextMuted ? 0.0 : 1.0);
    }
  }

  Future<void> _toggleFullscreen() async {
    final entering = !_isFullscreen;
    setState(() => _isFullscreen = entering);
    if (entering) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      final size = _controller?.value.size;
      final isLandscapeVideo =
          size == null || size.height == 0 || size.width >= size.height;
      if (isLandscapeVideo) {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    } else {
      await _restoreSystemOrientationAndUi();
    }
  }

  Future<void> _restoreSystemOrientationAndUi() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const []);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_handleControllerUpdate);
      if (controller.value.isInitialized && controller.value.isPlaying) {
        unawaited(controller.pause());
      }
      unawaited(controller.dispose());
    }
    if (_isFullscreen) {
      unawaited(_restoreSystemOrientationAndUi());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _isFullscreen) {
          unawaited(_restoreSystemOrientationAndUi());
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF070D0B),
        appBar: _isFullscreen
            ? null
            : AppBar(
                backgroundColor: const Color(0xFF0C1713),
                foregroundColor: Colors.white,
                elevation: 0,
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.recording.meetingName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      widget.recording.formattedDateTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: const Color(0xFFB5CEC3),
                      ),
                    ),
                  ],
                ),
                actions: [
                  if (controller?.value.isInitialized == true &&
                      _errorText == null)
                    IconButton(
                      tooltip: 'Mốc thời gian',
                      onPressed: _showMarks,
                      icon: const Icon(Icons.bookmarks_outlined),
                    ),
                  if (widget.onShare != null && _errorText == null)
                    Builder(
                      builder: (buttonContext) => IconButton(
                        tooltip: 'Chia sẻ',
                        onPressed: () => widget.onShare!(buttonContext),
                        icon: const Icon(Icons.share_outlined),
                      ),
                    ),
                ],
              ),
        body: SafeArea(
          child: _initializing
              ? const _PlayerLoadingView()
              : _errorText != null || controller == null
              ? _PlayerErrorView(
                  message: _errorText ?? 'Video bị lỗi hoặc không được hỗ trợ.',
                  onClose: () => Navigator.of(context).maybePop(),
                )
              : ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final rawAspect = value.aspectRatio;
                    final aspectRatio = (rawAspect.isFinite && rawAspect > 0.1)
                        ? rawAspect
                        : (16 / 9);
                    final totalMs = value.duration.inMilliseconds
                        .clamp(0, 86400000)
                        .toDouble();
                    final currentMs =
                        (_dragMs ?? value.position.inMilliseconds.toDouble())
                            .clamp(0.0, totalMs > 0 ? totalMs : 1.0);
                    final displayedPosition = Duration(
                      milliseconds: currentMs.round(),
                    );

                    return Column(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(
                              () => _controlsVisible = !_controlsVisible,
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Center(
                                  child: AspectRatio(
                                    aspectRatio: aspectRatio,
                                    child: VideoPlayer(controller),
                                  ),
                                ),
                                if (value.isBuffering)
                                  const CircularProgressIndicator(
                                    color: AppColors.darkPrimary,
                                  ),
                                if (_isFullscreen && _controlsVisible)
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    child: IconButton(
                                      tooltip: 'Thoát toàn màn hình',
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black54,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _toggleFullscreen,
                                      icon: const Icon(
                                        Icons.arrow_back_rounded,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (_controlsVisible)
                          _PlayerControlsBar(
                            isPlaying: value.isPlaying,
                            isMuted: _isMuted,
                            isFullscreen: _isFullscreen,
                            position: displayedPosition,
                            duration: value.duration,
                            sliderValue: currentMs,
                            sliderMax: totalMs > 0 ? totalMs : 1.0,
                            sliderEnabled: totalMs > 0,
                            onPlayPause: _togglePlayPause,
                            onRewind10: () =>
                                _seekRelative(const Duration(seconds: -10)),
                            onForward10: () =>
                                _seekRelative(const Duration(seconds: 10)),
                            onMuteToggle: _toggleMute,
                            onFullscreenToggle: _toggleFullscreen,
                            onSliderChanged: (ms) =>
                                setState(() => _dragMs = ms),
                            onSliderChangeEnd: (ms) async {
                              setState(() => _dragMs = null);
                              await _seekToMilliseconds(ms);
                            },
                          ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _PlayerControlsBar extends StatelessWidget {
  const _PlayerControlsBar({
    required this.isPlaying,
    required this.isMuted,
    required this.isFullscreen,
    required this.position,
    required this.duration,
    required this.sliderValue,
    required this.sliderMax,
    required this.sliderEnabled,
    required this.onPlayPause,
    required this.onRewind10,
    required this.onForward10,
    required this.onMuteToggle,
    required this.onFullscreenToggle,
    required this.onSliderChanged,
    required this.onSliderChangeEnd,
  });

  final bool isPlaying;
  final bool isMuted;
  final bool isFullscreen;
  final Duration position;
  final Duration duration;
  final double sliderValue;
  final double sliderMax;
  final bool sliderEnabled;
  final VoidCallback onPlayPause;
  final VoidCallback onRewind10;
  final VoidCallback onForward10;
  final VoidCallback onMuteToggle;
  final VoidCallback onFullscreenToggle;
  final ValueChanged<double> onSliderChanged;
  final ValueChanged<double> onSliderChangeEnd;

  static String _clock(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xEB0C1713),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.space12,
        AppDimensions.space6,
        AppDimensions.space12,
        AppDimensions.space12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.darkPrimary,
              inactiveTrackColor: Colors.white24,
              thumbColor: AppColors.darkPrimary,
              overlayColor: AppColors.darkPrimary.withValues(alpha: 0.2),
              trackHeight: 3.5,
            ),
            child: Slider(
              key: const Key('recording-player-slider'),
              min: 0.0,
              max: sliderMax,
              value: sliderValue,
              onChanged: sliderEnabled ? onSliderChanged : null,
              onChangeEnd: sliderEnabled ? onSliderChangeEnd : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _clock(position),
                  key: const Key('recording-player-position'),
                  style: AppTextStyles.caption.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _clock(duration),
                  key: const Key('recording-player-duration'),
                  style: AppTextStyles.caption.copyWith(
                    color: const Color(0xFFB5CEC3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                key: const Key('recording-player-mute'),
                tooltip: isMuted ? 'Bật âm thanh' : 'Tắt âm thanh',
                color: Colors.white,
                onPressed: onMuteToggle,
                icon: Icon(
                  isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                ),
              ),
              IconButton(
                key: const Key('recording-player-rewind'),
                tooltip: 'Tua lùi 10 giây',
                color: Colors.white,
                onPressed: onRewind10,
                icon: const Icon(Icons.replay_10_rounded),
              ),
              FilledButton(
                key: const Key('recording-player-play-pause'),
                onPressed: onPlayPause,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.darkPrimary,
                  foregroundColor: const Color(0xFF071A12),
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(12),
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 28,
                ),
              ),
              IconButton(
                key: const Key('recording-player-forward'),
                tooltip: 'Tua tới 10 giây',
                color: Colors.white,
                onPressed: onForward10,
                icon: const Icon(Icons.forward_10_rounded),
              ),
              IconButton(
                key: const Key('recording-player-fullscreen'),
                tooltip: isFullscreen ? 'Thu nhỏ' : 'Toàn màn hình',
                color: Colors.white,
                onPressed: onFullscreenToggle,
                icon: Icon(
                  isFullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayerLoadingView extends StatelessWidget {
  const _PlayerLoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.darkPrimary),
          const SizedBox(height: AppDimensions.space14),
          Text(
            'Đang tải video...',
            style: AppTextStyles.body.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _PlayerErrorView extends StatelessWidget {
  const _PlayerErrorView({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.error_outline_rounded,
                color: Color(0xFFFF7A82),
                size: 32,
              ),
            ),
            const SizedBox(height: AppDimensions.space14),
            Text(
              'Không thể phát video',
              style: AppTextStyles.sectionTitle.copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppDimensions.space8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: const Color(0xFFC2D6CC),
              ),
            ),
            const SizedBox(height: AppDimensions.space20),
            FilledButton.icon(
              onPressed: onClose,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.darkPrimary,
                foregroundColor: const Color(0xFF071A12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Quay lại'),
            ),
          ],
        ),
      ),
    );
  }
}
