import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../api/media_api.dart';
import '../api/collaboration_api.dart';
import '../services/adaptive_video_service.dart';
import '../api/signaling_client.dart';
import '../model/participant.dart';
import '../services/audio_service.dart';
import '../services/camera_service.dart';
import '../services/media_publisher.dart';
import '../services/permission_service.dart';
import '../services/room_session_service.dart';
import '../services/session_service.dart';
import '../services/screen_share_service.dart';
import '../services/webrtc_service.dart';
import 'effect_controller.dart';

/// Kết quả khi người dùng bấm bật/tắt Camera hoặc Micro trên giao diện.
enum MediaToggleOutcome {
  enabled,
  disabled,
  permissionDenied,
  permissionPermanentlyDenied,
  hardwareFailed,
}

/// Kết quả khi người dùng bấm bắt đầu chia sẻ màn hình và âm thanh.
enum ScreenShareOutcome {
  started,
  startedWithoutAudio,
  cancelled,
  unsupportedPlatform,
  audioPermissionDenied,
  audioPermissionPermanentlyDenied,
  failed,
}

/// Owns the preview and publishes only after the room is activated.
final class MediaController extends ChangeNotifier with WidgetsBindingObserver {
  MediaController(
    this.effects, {
    this.roomSession,
    PermissionService? permission,
    AudioService? audio,
    ScreenService? screen,
    bool initialFrontCamera = true,
    bool initialSpeakerphone = true,
    String? initialInputId,
    String? initialOutputId,
    CameraService Function(void Function(CameraMessage))? createCamera,
    MediaApi Function(SignalGateway signal, String roomId)? createMediaApi,
    this._remoteVideoGateway,
    this._createPeer,
    bool activateRoomImmediately = false,
  }) : _ownsEffects = false,
       permission = permission ?? PermissionService(),
       audio =
           audio ??
           AudioService(
             initialSpeakerphone: initialSpeakerphone,
             initialInputId: initialInputId,
             initialOutputId: initialOutputId,
           ),
       screen = screen ?? ScreenService(),
       _createMediaApi = createMediaApi ?? MediaApi.new,
       _roomMediaActive = activateRoomImmediately {
    _front = initialFrontCamera;
    _init(createCamera);
  }

  MediaController.offline({
    this.roomSession,
    PermissionService? permission,
    AudioService? audio,
    ScreenService? screen,
    CameraService Function(void Function(CameraMessage))? createCamera,
    MediaApi Function(SignalGateway signal, String roomId)? createMediaApi,
    this._remoteVideoGateway,
    this._createPeer,
    bool activateRoomImmediately = false,
  }) : effects = EffectController.offline(),
       _ownsEffects = true,
       permission = permission ?? PermissionService(),
       audio = audio ?? AudioService(),
       screen = screen ?? ScreenService(),
       _createMediaApi = createMediaApi ?? MediaApi.new,
       _roomMediaActive = activateRoomImmediately {
    _init(createCamera);
  }

  final EffectController effects;
  final bool _ownsEffects;
  final RoomSessionService? roomSession;
  final PermissionService permission;
  final AudioService audio;
  final ScreenService screen;
  bool _screenAudioPublished = false;
  bool _sharePending = false;
  int _shareEpoch = 0;
  Future<void>? _shareClosing;
  String? _screenShareNotice;

  bool get sharing => screen.active;
  bool sharingPublished = false, micPublished = false;
  bool get sharingAudio => screen.active && _screenAudioPublished;
  bool get sharingAppOnly => screen.appOnly;
  bool get shareStarting =>
      _sharePending || screen.starting || _shareClosing != null;
  bool get isScreenShareSupported => screen.isSupportedPlatform;
  String? get screenShareNotice => _screenShareNotice;
  bool usingTurn = false;
  RTCVideoRenderer? get remoteScreen => _rtc?.screen;
  String? get remoteScreenSharerId => _rtc?.screenSharerParticipantId;
  bool get hasRemoteScreen => _rtc?.hasRemoteScreen ?? false;
  String? get remoteScreenPublicationId => _rtc?.remoteScreenPublication;
  bool get hasRemoteScreenAudio => _rtc?.hasRemoteScreenAudio ?? false;
  ({String room, String owner, String id, String peer, String publication})?
  get scanSource {
    final session = roomSession;
    final room = session?.room?.roomId;
    if (_closed ||
        room == null ||
        !joined ||
        session?.signal.connected != true) {
      return null;
    }
    final remote = remoteScreenSharerId;
    if (remote != null) {
      final source = receivedTracks
          .where((t) => t.kind == 'SCREEN' && t.participantId == remote)
          .firstOrNull;
      final publication = _rtc?.remoteScreenPublication;
      if (source == null || publication == null) return null;
      return (
        room: room,
        owner: remote,
        id: source.id,
        peer: source.peer,
        publication: publication,
      );
    }
    final track = screen.stream?.getVideoTracks().firstOrNull;
    final publication = _rtc?.publicationOf('SCREEN');
    if (track == null ||
        track.id == null ||
        !track.enabled ||
        !sharing ||
        publication == null) {
      return null;
    }
    return (
      room: room,
      owner: session!.selfParticipantId!,
      id: track.id!,
      peer: '',
      publication: publication,
    );
  }

  Iterable<ReceivedTrack> get receivedTracks =>
      _rtc?.receivedTracks ?? const [];
  Future<void>? _joiningMedia;
  AdaptiveVideoService? _monitor;
  AdaptiveVideoService? get monitor => _monitor;
  String? stagePrimary;
  int _stageRevision = -1;
  void _stage(Map<String, dynamic> body) {
    final revision = body['revision'], primary = body['primary'];
    if (revision is! int ||
        revision <= _stageRevision ||
        (primary != null && primary is! String)) {
      return;
    }
    _stageRevision = revision;
    stagePrimary = primary as String?;
    _notify();
  }

  Future<void> _watchStage(CollaborationApi api, int epoch) async {
    try {
      final initial = await api.watchStage();
      if (!_closed && epoch == _rtcJoinEpoch && joined) _stage(initial);
    } catch (_) {
      // Local WebRTC audio levels are still available without stage support.
    }
  }

  void _stopMonitor() {
    _monitor?.dispose();
    _monitor = null;
    _stageRevision = -1;
    stagePrimary = null;
  }

  bool _micPending = false;
  int _cameraGeneration = 0;
  bool _requestingCamera = false;
  Future<void>? _cameraClosing;
  final MediaApi Function(SignalGateway signal, String roomId) _createMediaApi;
  final RemoteVideoGateway? _remoteVideoGateway;
  final PeerFactory? _createPeer;

  SessionService? get session => effects.session ?? roomSession?.session;
  SignalGateway? get _signal => roomSession?.signal ?? session?.signal;

  late final CameraService camera;
  WebRtcService? _rtc;
  String? _activeRoomId;
  int _rtcJoinEpoch = 0;

  final List<StreamSubscription<SignalEvent>> _signalSubs = [];
  int? _user;
  Timer? _slider;
  Completer<MediaToggleOutcome>? _pendingCameraStart;

  bool _closed = false;
  bool _disposed = false;
  bool _front = true;
  String? _selectedCameraDeviceId;
  bool _wantCamera = false;
  bool _roomMediaActive;
  bool _inMeetingView = false;
  bool _wasReconnecting = false;
  int _edit = -1;
  bool _allowed = true;

  bool enabled = false;
  bool starting = false;
  bool configured = false;
  bool published = false;
  String? error;
  static const _attachProblem = 'Chưa gắn được bộ lọc camera.';
  static const _frameProblem = 'Lỗi xử lý hình ảnh camera.';

  void _clearVisionError() {
    if (error == _attachProblem || error == _frameProblem) error = null;
  }

  bool get cameraEnabled => enabled;
  bool get micEnabled => audio.enabled;
  bool get speakerphoneOn => audio.speakerphoneOn;
  List<MediaDeviceOption> get micDevices => audio.devices;
  List<MediaDeviceOption> get cameraDevices => camera.devices;

  bool get closed => _closed;
  bool get inMeetingView => _inMeetingView;
  bool get roomMediaActive => _roomMediaActive;
  bool get joined => roomSession?.phase == RoomSessionPhase.joined;
  bool get waiting => roomSession?.isWaitingApproval ?? false;
  bool get joining => roomSession?.phase == RoomSessionPhase.joining;
  bool get preview => !joined || !_roomMediaActive;
  Participant? get me => roomSession?.selfParticipant;
  bool get allowed => _allowed;

  bool get canStart =>
      !_closed &&
      configured &&
      !effects.restoring &&
      !starting &&
      !_requestingCamera &&
      !enabled &&
      roomSession?.phase != RoomSessionPhase.reconnecting &&
      !joining;

  RTCVideoRenderer? rendererFor(String participantId) =>
      _rtc?.rendererFor(participantId);

  bool hasRemoteVideo(String participantId) =>
      _rtc?.hasRemoteVideo(participantId) ?? false;

  Set<String> get subscribedParticipants =>
      _rtc?.subscribedParticipants ?? const {};

  void _init(
    CameraService Function(void Function(CameraMessage))? createCamera,
  ) {
    camera = (createCamera ?? CameraService.new)(_message);
    // Chỉ đặt hướng mặc định, không xin quyền hoặc bật camera.
    if (camera.selectedDeviceId == null) camera.isFrontCamera = _front;
    audio.addListener(_notify);
    _user = session?.user?.id;
    session?.addListener(_identity);
    effects.addListener(_configure);
    roomSession?.addListener(_onRoomSessionChanged);
    _subscribeMediaSignals();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
    if (_roomMediaActive && joined) {
      unawaited(_ensureRtcJoined());
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _identity() {
    if (session != null && session!.user?.id != _user) {
      _finish();
    }
  }

  void _subscribeMediaSignals() {
    final sig = _signal;
    if (sig == null) return;
    const types = [
      'MEDIA_SOURCES',
      'DIRECT_ANSWER',
      'DIRECT_RESET',
      'DIRECT_TURN',
      'DIRECT_FAILED',
      'PUBLISH_STOPPED',
      'MEETING_STAGE',
    ];
    for (final type in types) {
      _signalSubs.add(
        sig.onEvent(
          type,
          (e) => handleRoomEvent(e.type, e.roomId, e.revision, e.body),
        ),
      );
    }
  }

  Future<void> _open() async {
    try {
      await camera.open();
      _notify();
    } catch (_) {
      _fail('Thiết bị không mở được camera.');
    }
  }

  void _fail(String text) {
    error = text;
    _notify();
  }

  int _brightness = 0, _smooth = 0;
  int get brightness => _brightness;
  int get smooth => _smooth;

  void tuneCamera({int? brightness, int? smooth}) {
    if (_closed) return;
    _brightness = (brightness ?? _brightness).clamp(-25, 25);
    _smooth = (smooth ?? _smooth).clamp(0, 60);
    _configure(force: true);
    _notify();
  }

  Map<String, dynamic> _cameraRecipe(bool preview) => {
    ...effects.recipe(preview: preview),
    if (_brightness != 0 || _smooth != 0)
      'tuning': {'brightness': _brightness, 'smooth': _smooth},
  };

  void _configure({bool force = false}) {
    if (_closed || !camera.ready || effects.restoring) {
      return;
    }
    if (!force && _edit == effects.edit) {
      return;
    }
    _edit = effects.edit;
    if (effects.choiceError != null && _wantCamera) {
      unawaited(stop());
      error = effects.choiceError;
    }
    _slider?.cancel();
    _slider = Timer(const Duration(milliseconds: 80), () {
      if (!_closed) {
        unawaited(camera.configure(_cameraRecipe(preview)));
      }
    });
  }

  void _permission(bool value) {
    _allowed = value;
    camera.allowStickers(value);
  }

  void _completePendingStart(MediaToggleOutcome outcome) {
    final pending = _pendingCameraStart;
    if (pending != null && !pending.isCompleted) {
      pending.complete(outcome);
    }
    _pendingCameraStart = null;
  }

  void _message(CameraMessage m) {
    if (_closed) return;
    switch (m['event']) {
      case 'ready':
        configured = true;
        _permission(me?.canUseStickers ?? true);
        _configure(force: true);
      case 'configured':
        configured = true;
      case 'visionReady':
        _clearVisionError();
      case 'devices':
        if (camera.devices.isNotEmpty &&
            !camera.devices.any((d) => d.deviceId == camera.selectedDeviceId)) {
          camera.selectedDeviceId = camera.selectedDevice?.deviceId;
        }
        _selectedCameraDeviceId ??= camera.selectedDevice?.deviceId;
        _front = camera.isFrontCamera;
      case 'camera':
        if (!_wantCamera) return;
        starting = false;
        enabled = true;
        _front = camera.isFrontCamera;
        _selectedCameraDeviceId = camera.selectedDeviceId;
        _completePendingStart(MediaToggleOutcome.enabled);
      case 'error':
        final code = m['code'];
        if (code == 'DENIED') {
          _completePendingStart(MediaToggleOutcome.permissionDenied);
        } else if (code != 'VISION' && code != 'RECEIVE') {
          _completePendingStart(MediaToggleOutcome.hardwareFailed);
        }
        if (code != 'VISION' && code != 'RECEIVE') {
          unawaited(stop());
        }
        error = switch (code) {
          'VISION' => m['stage'] == 'attach' ? _attachProblem : _frameProblem,
          'DENIED' => 'Cần cấp quyền camera trong Cài đặt để xem trước.',
          'VIDEO' =>
            'Không phát được video. Kiểm tra kết nối rồi bật lại camera.',
          'RECEIVE' => 'Không nhận được video của thành viên.',
          'RECIPE' => 'Không áp dụng được hiệu ứng. Hãy đặt lại lựa chọn.',
          'ENGINE' => 'Không tải được trình xử lý camera.',
          _ => 'Không mở được camera. Kiểm tra quyền camera.',
        };
    }
    _notify();
  }

  /// Nạp danh sách thiết bị camera và micro (qua `flutter_webrtc`).
  Future<void> loadInitialDevices() async {
    await Future.wait([camera.refreshDevices(), audio.refreshDevices()]);
    _notify();
  }

  /// Bật/tắt micro qua `flutter_webrtc` và đồng bộ `SET_MEDIA_STATE` nếu đang trong phòng.
  Future<MediaToggleOutcome> toggleMic() async {
    if (_closed || _micPending) return MediaToggleOutcome.hardwareFailed;
    if (audio.enabled) {
      await _disableMic();
      return MediaToggleOutcome.disabled;
    }
    _micPending = true;
    final sessionEpoch = _deviceEpoch;
    try {
      final perm = await permission.requestMicrophone();
      if (_closed || sessionEpoch != _deviceEpoch) {
        return MediaToggleOutcome.disabled;
      }
      if (perm == DevicePermissionResult.permanentlyDenied) {
        return MediaToggleOutcome.permissionPermanentlyDenied;
      }
      if (perm != DevicePermissionResult.granted) {
        return MediaToggleOutcome.permissionDenied;
      }
      if (!await audio.enable()) return MediaToggleOutcome.hardwareFailed;
      if (joined && _roomMediaActive) {
        await _syncServerMediaState();
        await _ensureRtcJoined();
        if (_rtc?.active == true) {
          await _publish('AUDIO');
        }
      }
      return audio.enabled
          ? MediaToggleOutcome.enabled
          : MediaToggleOutcome.hardwareFailed;
    } finally {
      _micPending = false;
      _notify();
    }
  }

  int _deviceEpoch = 0;
  Future<void> _disableMic({bool server = true}) async {
    micPublished = false;
    final wasOn = audio.enabled;
    _rtc?.stop('AUDIO');
    await audio.disable();
    if (server && wasOn && joined && _roomMediaActive) {
      await _stopSignal('AUDIO');
      await _syncServerMediaState();
    }
  }

  Future<void> _stopSignal(String kind) async {
    try {
      await _rtc?.api.send('${kind}_STOP');
    } catch (_) {}
  }

  /// Bắt đầu chia sẻ màn hình (và âm thanh hệ thống nếu [shareAudio] bật).
  ///
  /// Phát `SCREEN_PUBLISH` trước, sau khi có `publication` mới phát `SCREEN_AUDIO_PUBLISH`
  /// kèm `publication` của `SCREEN` theo đúng `docs/api/media_webrtc.md`.
  Future<ScreenShareOutcome> startSharing({
    required bool appOnly,
    bool shareAudio = false,
  }) async {
    if (!screen.isSupportedPlatform) {
      _fail(
        'Thiết bị hiện tại chưa hỗ trợ chia sẻ màn hình (hiện hỗ trợ Android).',
      );
      return ScreenShareOutcome.unsupportedPlatform;
    }
    if (_closed || !joined || !_roomMediaActive || shareStarting || sharing) {
      return ScreenShareOutcome.cancelled;
    }
    final epoch = ++_shareEpoch;
    bool cancelled() => epoch != _shareEpoch || _closed || !joined;
    _sharePending = true;
    error = null;
    _screenShareNotice = null;
    _notify();
    try {
      if (shareAudio) {
        final perm = await permission.requestMicrophone();
        if (cancelled()) {
          return ScreenShareOutcome.cancelled;
        }
        if (perm == DevicePermissionResult.permanentlyDenied) {
          _fail(
            'Quyền thu âm đang bị chặn. Hãy mở Cài đặt hoặc tắt chia sẻ âm thanh.',
          );
          return ScreenShareOutcome.audioPermissionPermanentlyDenied;
        }
        if (perm != DevicePermissionResult.granted) {
          _fail('Bạn chưa cấp quyền thu âm để chia sẻ âm thanh hệ thống.');
          return ScreenShareOutcome.audioPermissionDenied;
        }
      }

      final capture = await screen.start(
        fullScreenOnly: !appOnly,
        shareAudio: shareAudio,
        onEnded: () {
          if (!cancelled()) unawaited(stopSharing());
        },
      );
      if (capture == null) return ScreenShareOutcome.cancelled;
      if (cancelled()) {
        await screen.stop();
        return ScreenShareOutcome.cancelled;
      }
      _notify();
      await _syncServerMediaState();
      if (cancelled()) return ScreenShareOutcome.cancelled;
      await _ensureRtcJoined();
      if (cancelled()) return ScreenShareOutcome.cancelled;
      if (_rtc?.active != true) throw StateError('Media inactive');

      final screenOk = await _publish('SCREEN');
      if (cancelled()) {
        return error == null
            ? ScreenShareOutcome.cancelled
            : ScreenShareOutcome.failed;
      }
      if (!screenOk || !sharing) {
        await stopSharing();
        return ScreenShareOutcome.failed;
      }

      if (capture.hasAudio) {
        final screenPubId = _rtc?.publicationOf('SCREEN');
        final audioOk = await _publish(
          'SCREEN_AUDIO',
          screenPublication: screenPubId,
        );
        if (cancelled() || !sharing) return ScreenShareOutcome.cancelled;
        if (audioOk && screen.audioActive) {
          _screenAudioPublished = true;
          unawaited(screen.updateNotification(sharingAudio: true));
          _notify();
          return ScreenShareOutcome.started;
        }
        await stopScreenAudio();
        if (cancelled()) return ScreenShareOutcome.cancelled;
        _screenAudioPublished = false;
        _screenShareNotice = 'Không phát được âm thanh chia sẻ. Đang tiếp tục chia sẻ hình ảnh màn hình.';
        _notify();
        return ScreenShareOutcome.startedWithoutAudio;
      }

      if (capture.audioNotice != null) {
        _screenShareNotice = capture.audioNotice;
        _notify();
        return ScreenShareOutcome.startedWithoutAudio;
      }
      return ScreenShareOutcome.started;
    } catch (_) {
      if (cancelled()) return ScreenShareOutcome.cancelled;
      await stopSharing();
      _fail(
        'Không thể chia sẻ màn hình. Hãy kiểm tra quyền chia sẻ của phòng.',
      );
      return ScreenShareOutcome.failed;
    } finally {
      _sharePending = false;
      _notify();
    }
  }

  /// Tắt riêng kênh âm thanh chia sẻ (`SCREEN_AUDIO_STOP`) mà không làm gián đoạn hình ảnh.
  Future<void> stopScreenAudio({bool server = true}) async {
    if (!sharing || (!_screenAudioPublished && !screen.audioActive)) return;
    final epoch = _shareEpoch;
    _screenAudioPublished = false;
    _rtc?.stop('SCREEN_AUDIO');
    await screen.stopAudioTrack();
    if (server && epoch == _shareEpoch && joined && _roomMediaActive) {
      await _stopSignal('SCREEN_AUDIO');
    }
    _notify();
  }

  /// Dừng toàn bộ phiên chia sẻ màn hình (`SCREEN_AUDIO_STOP` + `SCREEN_STOP`) và dịch vụ nền.
  Future<void> stopSharing({bool server = true}) async {
    if (_shareClosing case final pending?) return pending;
    _shareEpoch++;
    final closing = _shareClosing = _closeSharing(server);
    try {
      await closing;
    } finally {
      _shareClosing = null;
      _notify();
    }
  }

  Future<void> _closeSharing(bool server) async {
    sharingPublished = false;
    final rtc = _rtc;
    final wasOn = sharing;
    final wasAudioOn = _screenAudioPublished || screen.audioActive;
    _screenAudioPublished = false;
    _screenShareNotice = null;
    _rtc?.stop('SCREEN_AUDIO');
    _rtc?.stop('SCREEN');
    await screen.stop();
    if (wasOn && server && joined && _roomMediaActive && rtc == _rtc) {
      if (wasAudioOn) {
        await _stopSignal('SCREEN_AUDIO');
      }
      if (rtc != _rtc) return;
      await _stopSignal('SCREEN');
      await _syncServerMediaState();
    }
  }

  Future<bool> _publish(String kind, {String? screenPublication}) async {
    final rtc = _rtc;
    final shareEpoch = _shareEpoch;
    if (_closed || !_roomMediaActive || !joined || rtc == null || !rtc.active) {
      return false;
    }
    final stream = switch (kind) {
      'VIDEO' => enabled && _wantCamera ? camera.stream : null,
      'AUDIO' => audio.enabled ? audio.stream : null,
      'SCREEN' => screen.stream,
      'SCREEN_AUDIO' => screen.audioActive ? screen.stream : null,
      _ => null,
    };
    if (stream == null) return false;
    final ok = await rtc.publish(
      kind,
      stream,
      screenPublication: screenPublication,
    );
    if (rtc == _rtc && !_closed) {
      if (kind == 'AUDIO' && stream == audio.stream && audio.enabled) {
        micPublished = ok;
        _notify();
      }
      if (kind == 'SCREEN' &&
          stream == screen.stream &&
          sharing &&
          shareEpoch == _shareEpoch &&
          _shareClosing == null) {
        sharingPublished = ok;
        _notify();
      }
    }
    if (kind == 'VIDEO' &&
        ok &&
        rtc == _rtc &&
        stream == camera.stream &&
        _wantCamera) {
      published = true;
      _notify();
    }
    return ok;
  }

  void _publishError(String kind) {
    if (_closed) return;
    switch (kind) {
      case 'AUDIO':
        unawaited(_disableMic());
        _fail('Không truyền được âm thanh. Hãy thử bật lại micro.');
      case 'SCREEN':
        unawaited(stopSharing());
        _fail(
          'Không chia sẻ được màn hình. Kiểm tra quyền chia sẻ hoặc người đang trình chiếu.',
        );
      case 'SCREEN_AUDIO':
        unawaited(stopScreenAudio());
        _screenShareNotice = 'Không phát được âm thanh chia sẻ. Đang tiếp tục chia sẻ hình ảnh màn hình.';
        _notify();
      case 'VIDEO':
        unawaited(stop());
        _fail('Không phát được video. Kiểm tra kết nối rồi bật lại camera.');
    }
  }

  /// Bật/tắt camera qua `flutter_webrtc` và đồng bộ `VIDEO_PUBLISH` + `SET_MEDIA_STATE`.
  Future<MediaToggleOutcome> toggleCamera() async {
    if (_closed) return MediaToggleOutcome.hardwareFailed;
    if (enabled || starting || _wantCamera) {
      await stop();
      return MediaToggleOutcome.disabled;
    }
    if (_requestingCamera) {
      return MediaToggleOutcome.hardwareFailed;
    }
    final generation = _cameraGeneration;
    _requestingCamera = true;
    final DevicePermissionResult perm;
    try {
      perm = await permission.requestCamera();
    } finally {
      _requestingCamera = false;
    }
    if (generation != _cameraGeneration || _closed) {
      return MediaToggleOutcome.disabled;
    }
    if (perm == DevicePermissionResult.permanentlyDenied) {
      error = 'Quyền camera đã bị chặn. Hãy mở Cài đặt để cấp quyền.';
      _notify();
      return MediaToggleOutcome.permissionPermanentlyDenied;
    }
    if (perm != DevicePermissionResult.granted) {
      error = 'Cần cấp quyền camera trong Cài đặt để xem trước.';
      _notify();
      return MediaToggleOutcome.permissionDenied;
    }
    return _startInternal();
  }

  /// Bật camera (dùng cho `LiveCamera` và các luồng gọi trực tiếp).
  Future<void> start() async {
    if (!canStart || _closed) return;
    await toggleCamera();
  }

  Future<MediaToggleOutcome> _startInternal({(bool, String?)? fallback}) async {
    if (_closed) return MediaToggleOutcome.hardwareFailed;
    final generation = ++_cameraGeneration;
    bool stale() => generation != _cameraGeneration || _closed;
    starting = _wantCamera = true;
    error = null;
    final completer = Completer<MediaToggleOutcome>();
    _pendingCameraStart = completer;
    _notify();

    try {
      await _cameraClosing;
      if (stale()) return MediaToggleOutcome.disabled;
      if (joined && _roomMediaActive) {
        await _ensureRtcJoined();
        if (stale()) return MediaToggleOutcome.disabled;
        if (!_wantCamera || _closed) {
          _completePendingStart(MediaToggleOutcome.disabled);
          return MediaToggleOutcome.disabled;
        }
        await _syncServerMediaState(cameraOverride: true);
        if (stale()) return MediaToggleOutcome.disabled;
        if (!_wantCamera || _closed) {
          _completePendingStart(MediaToggleOutcome.disabled);
          return MediaToggleOutcome.disabled;
        }
      }
      _slider?.cancel();
      if (!effects.restoring && effects.choiceError == null) {
        try {
          await camera.configure(_cameraRecipe(preview));
        } catch (_) {}
      }
      if (!_wantCamera || stale()) return MediaToggleOutcome.disabled;
      await camera.start(_front, deviceId: _selectedCameraDeviceId);
      if (stale()) return await completer.future;
      await _publish('VIDEO');
      return await completer.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => enabled
            ? MediaToggleOutcome.enabled
            : MediaToggleOutcome.hardwareFailed,
      );
    } catch (_) {
      if (stale()) return MediaToggleOutcome.disabled;
      await stop();
      if (fallback != null && !_closed && _cameraGeneration == generation + 1) {
        _front = fallback.$1;
        _selectedCameraDeviceId = fallback.$2;
        final restored = await _startInternal();
        if (restored == MediaToggleOutcome.enabled) {
          _fail('Không mở được camera mới. Đã khôi phục camera trước đó.');
        }
        return restored;
      }
      _fail('Không thể bật camera. Hãy thử lại.');
      _completePendingStart(MediaToggleOutcome.hardwareFailed);
      return MediaToggleOutcome.hardwareFailed;
    }
  }

  /// Lật nhanh camera trước / sau.
  Future<void> flip() async {
    if (!enabled || camera.switching) return;
    if (camera.stream != null && camera.devices.length == 2) {
      error = null;
      if (!await camera.switchLens() && enabled) {
        _fail(
          'Ống kính đã chọn không trả về hình ảnh. Đang giữ camera hiện tại.',
        );
      }
      return;
    }
    final target = camera.devices
        .where((d) => d.isFrontFacing != _front)
        .firstOrNull;
    if (target == null) {
      _fail('Không có camera khác trên thiết bị.');
      return;
    }
    await _replaceCamera(target);
  }

  bool _changingDevice = false;

  Future<void> _replaceCamera(MediaDeviceOption target) async {
    if (_changingDevice || starting || _closed) return;
    _changingDevice = true;
    final previous = (_front, _selectedCameraDeviceId);
    final generation = _cameraGeneration;
    try {
      await stop();
      if (_closed || _cameraGeneration != generation + 1) return;
      _front = target.isFrontFacing;
      _selectedCameraDeviceId = target.deviceId;
      await _startInternal(fallback: previous);
    } finally {
      _changingDevice = false;
    }
  }

  /// Tắt camera và gửi `VIDEO_STOP` + `SET_MEDIA_STATE` nếu đang phát trong phòng.
  Future<void> stop({bool server = true}) async {
    _cameraGeneration++;
    _clearVisionError();
    final wasOn = _wantCamera || enabled;
    enabled = starting = published = _wantCamera = false;
    _completePendingStart(MediaToggleOutcome.disabled);
    _rtc?.stop('VIDEO');
    final previous = _cameraClosing;
    final closing = _cameraClosing = Future.wait([?previous, camera.stop()])
        .then((_) {});
    _notify();
    await closing;
    if (_cameraClosing == closing) _cameraClosing = null;
    if (wasOn &&
        !_wantCamera &&
        server &&
        _roomMediaActive &&
        joined &&
        (_signal?.connected ?? false)) {
      try {
        await _rtc?.api.send('VIDEO_STOP');
      } catch (_) {}
      if (!_closed && !_wantCamera) {
        unawaited(_syncServerMediaState(cameraOverride: false));
      }
    }
  }

  /// Chọn thiết bị micro cụ thể theo [deviceId] qua `flutter_webrtc`.
  Future<void> selectMicDevice(String deviceId) async {
    await audio.selectDevice(deviceId);
    if (audio.enabled) await _publish('AUDIO');
  }

  /// Chọn ống kính camera cụ thể theo [deviceId] qua `flutter_webrtc`.
  Future<void> selectCameraDevice(String deviceId) async {
    if (_closed || _selectedCameraDeviceId == deviceId) return;
    if (camera.switching) return;
    if (enabled &&
        camera.stream != null &&
        camera.devices.length == 2 &&
        camera.devices.any(
          (d) => d.deviceId == deviceId && d.isFrontFacing != _front,
        )) {
      await flip();
      return;
    }
    final matched = camera.devices
        .where((d) => d.deviceId == deviceId)
        .firstOrNull;
    if (matched == null || starting) return;
    if (enabled || _wantCamera) return _replaceCamera(matched);
    _selectedCameraDeviceId = deviceId;
    _front = matched.isFrontFacing;
    camera.selectedDeviceId = matched.deviceId;
    camera.isFrontCamera = _front;
    _notify();
  }

  /// Bật hoặc tắt Loa ngoài (`true`: Loa ngoài, `false`: Loa thoại / Tai nghe).
  Future<void> setSpeakerphone(bool on) => audio.setSpeakerphone(on);

  /// Đổi nhanh chế độ Loa ngoài ↔ Loa thoại / Tai nghe.
  Future<void> toggleSpeakerphone() => audio.toggleSpeakerphone();

  /// Mở Cài đặt ứng dụng của hệ điều hành khi quyền bị chặn vĩnh viễn.
  Future<bool> openAppSettings() => permission.openAppSettings();

  /// Chủ phòng thay đổi quyền dùng nhãn dán của thành viên qua [RoomSessionService].
  Future<void> setStickers(String participantId, bool granted) async {
    final rs = roomSession;
    if (rs == null || !rs.isHost) return;
    try {
      await rs.setStickers(
        targetParticipantId: participantId,
        allowed: granted,
      );
    } catch (_) {
      _fail('Không thay đổi được quyền nhãn dán.');
    }
  }

  /// Cập nhật danh sách thành viên đang hiển thị và ô ưu tiên `high` cho `flutter_webrtc`.
  void updateViewport({
    Set<String>? visibleParticipantIds,
    String? highPriorityParticipantId,
  }) {
    _rtc?.setViewport(
      visibleParticipantIds: visibleParticipantIds,
      highPriorityParticipantId: highPriorityParticipantId,
    );
  }

  /// Chuyển quyền gắn `RTCVideoView` sang `MeetingScreen` và kích hoạt phát/nhận WebRTC thật.
  Future<void> activateRoomMedia({bool inMeeting = true}) async {
    if (_closed) return;
    final changedMode = !_roomMediaActive || _inMeetingView != inMeeting;
    _roomMediaActive = true;
    _inMeetingView = inMeeting;
    await audio.applyOutput();
    if (changedMode) {
      _slider?.cancel();
      if (!effects.restoring && effects.choiceError == null) {
        try {
          await camera.configure(_cameraRecipe(false));
        } catch (_) {}
      }
      _notify();
    }
    if (joined) {
      await _ensureRtcJoined();
      await _syncServerMediaState();
    }
  }

  /// Chuyển quyền hiển thị `RTCVideoView` giữa `RoomWaitingScreen` và `MeetingScreen`.
  void setMeetingViewActive(bool active) {
    if (_inMeetingView == active) return;
    _inMeetingView = active;
    _notify();
  }

  Future<void> _syncServerMediaState({bool? cameraOverride}) async {
    final rs = roomSession;
    if (rs == null || !joined) return;
    try {
      await rs.updateMediaState(
        mic: audio.enabled,
        share: sharing,
        camera: cameraOverride ?? (enabled || _wantCamera),
      );
    } catch (_) {}
  }

  Future<void> _ensureRtcJoined() async {
    if (_joiningMedia case final pending?) return pending;
    final current = _joiningMedia = _joinMedia();
    try {
      await current;
    } finally {
      if (_joiningMedia == current) _joiningMedia = null;
    }
  }

  Future<void> _joinMedia() async {
    final rs = roomSession;
    final sig = _signal;
    final room = rs?.room;
    final selfId = rs?.selfParticipantId;
    if (_closed ||
        !_roomMediaActive ||
        rs == null ||
        !joined ||
        sig == null ||
        room == null ||
        selfId == null) {
      return;
    }

    if (_rtc != null && _rtc!.active && _activeRoomId == room.roomId) {
      return;
    }

    final joinEpoch = ++_rtcJoinEpoch;
    if (_rtc == null || _activeRoomId != room.roomId) {
      _rtc?.leaveMedia();
      _activeRoomId = room.roomId;
      _rtc = WebRtcService(
        _createMediaApi(sig, room.roomId),
        fetchHttpIce: session != null ? () => session!.api.get('ice') : null,
        onPublishError: _publishError,
        remoteGateway: _remoteVideoGateway,
        createPeer: _createPeer,
        onChanged: () {
          unawaited(audio.applyOutput());
          _notify();
        },
        onReceiveError: (msg) {
          error = msg;
          _notify();
        },
      );
    }

    try {
      await _rtc!.join(selfId, room.roomType == 'PERSONAL');
      if (_closed || joinEpoch != _rtcJoinEpoch) return;
      _stopMonitor();
      final api = CollaborationApi(sig, room.roomId);
      final rtc = _rtc!;
      _monitor = AdaptiveVideoService(
        () => rtc.statsPeers,
        _notify,
        api.speech,
        limits: session == null ? null : () => session!.policy.value,
        limitIncoming: rtc.limitIncomingVideo,
      )..start();
      unawaited(_watchStage(api, joinEpoch));
      await Future.wait([
        _publish('VIDEO'),
        _publish('AUDIO'),
        if (!_sharePending) _publish('SCREEN'),
      ]);
      if (!_closed &&
          !_sharePending &&
          joinEpoch == _rtcJoinEpoch &&
          screen.audioActive &&
          _rtc?.publicationOf('SCREEN') != null) {
        final audioOk = await _publish(
          'SCREEN_AUDIO',
          screenPublication: _rtc?.publicationOf('SCREEN'),
        );
        if (audioOk && !_closed && joinEpoch == _rtcJoinEpoch) {
          _screenAudioPublished = true;
          _notify();
        }
      }
    } catch (_) {
      if (!_closed && joinEpoch == _rtcJoinEpoch) {
        error = 'Kết nối media gặp sự cố. Hãy thử bật lại camera.';
        _notify();
      }
    }
  }

  void _resetDevices() {
    _stopMonitor();
    _deviceEpoch++;
    usingTurn = false;
    _joiningMedia = null;
    _rtcJoinEpoch++;
    _rtc?.leaveMedia();
    unawaited(stop(server: false));
    unawaited(_disableMic(server: false));
    unawaited(stopSharing(server: false));
  }

  void _onRoomSessionChanged() {
    if (_closed) return;
    final rs = roomSession;
    if (rs == null) return;

    if (joined) {
      _permission(rs.selfParticipant?.canUseStickers ?? true);
      if (_wasReconnecting) {
        _wasReconnecting = false;
      }
      if (_roomMediaActive) {
        unawaited(_ensureRtcJoined());
      }
      _notify();
      return;
    }

    if (rs.phase == RoomSessionPhase.reconnecting) {
      if (!_wasReconnecting) {
        _wasReconnecting = true;
        _resetDevices();
        _permission(false);
        _fail('Mất kết nối. Bật lại camera sau khi vào lại phòng.');
      }
      return;
    }

    if (rs.phase == RoomSessionPhase.closed ||
        (rs.phase == RoomSessionPhase.idle && _activeRoomId != null)) {
      _resetDevices();
      _activeRoomId = null;
      _rtc = null;
      _notify();
    }
  }

  /// Xử lý các sự kiện media đẩy từ WSS cho đúng phòng hiện tại.
  void handleRoomEvent(
    String type,
    String? roomId,
    int? revision,
    CameraMessage body,
  ) {
    final activeId = roomSession?.room?.roomId ?? _activeRoomId;
    final eventRoomId = roomId ?? (body['roomId'] as String?);
    if (_closed || activeId == null || eventRoomId != activeId) return;
    if (!joined) return;

    final selfId = roomSession?.selfParticipantId;
    if (type == 'MEETING_STAGE') {
      _stage(body);
      return;
    }
    if (type == 'PUBLISH_STOPPED' && body['participantId'] == selfId) {
      final kind = body['kind'];
      if (kind == 'VIDEO') {
        unawaited(stop(server: false));
        unawaited(_syncServerMediaState(cameraOverride: false));
        _fail('Chủ phòng đã tắt camera của bạn.');
      } else if (kind == 'SCREEN') {
        unawaited(stopSharing(server: false));
        unawaited(_syncServerMediaState());
        _fail('Chủ phòng đã dừng chia sẻ màn hình của bạn.');
      } else if (kind == 'SCREEN_AUDIO') {
        unawaited(stopScreenAudio(server: false));
        _fail('Chủ phòng đã tắt âm thanh chia sẻ của bạn.');
      } else if (kind == 'AUDIO') {
        _deviceEpoch++;
        unawaited(_disableMic(server: false));
        unawaited(_syncServerMediaState());
        _fail('Chủ phòng đã tắt micro của bạn.');
      }
      return;
    }

    if (type == 'MEDIA_SOURCES') {
      _rtc?.sources(body);
      return;
    }

    if (type == 'DIRECT_ANSWER') {
      if (_rtc != null) {
        unawaited(_rtc!.handleDirectAnswer(body));
      }
      return;
    }

    if (type == 'DIRECT_TURN') {
      usingTurn = true;
      _notify();
      return;
    }
    if (type == 'DIRECT_FAILED') {
      _fail('Không kết nối được với người bên kia.');
    }
    if (type == 'DIRECT_RESET') {
      _resetDevices();
      _fail('Đường truyền đã đặt lại. Hãy bật lại camera.');
      if (_roomMediaActive && joined) {
        unawaited(_ensureRtcJoined());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(stop());
    }
  }

  /// Dừng và giải phóng toàn bộ camera, micro và các PeerConnection nhận video.
  Future<void> releaseAll() async {
    _deviceEpoch++;
    await Future.wait([stop(), _disableMic(), stopSharing()]);
    await audio.releaseAll();
    _stopMonitor();
    _rtcJoinEpoch++;
    _activeRoomId = null;
    _rtc?.reset();
    _rtc = null;
    _roomMediaActive = false;
    _inMeetingView = false;
    _notify();
  }

  void _finish() {
    if (_closed) return;
    _stopMonitor();
    _closed = true;
    _rtcJoinEpoch++;
    _slider?.cancel();
    _completePendingStart(MediaToggleOutcome.disabled);
    _rtc?.reset();
    _rtc = null;
    unawaited(screen.stop());
    camera.dispose();
    audio.dispose();
    _notify();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    audio.removeListener(_notify);
    session?.removeListener(_identity);
    effects.removeListener(_configure);
    roomSession?.removeListener(_onRoomSessionChanged);
    for (final s in _signalSubs) {
      unawaited(s.cancel());
    }
    _signalSubs.clear();
    WidgetsBinding.instance.removeObserver(this);
    _finish();
    if (_ownsEffects) {
      effects.dispose();
    }
    super.dispose();
  }
}
