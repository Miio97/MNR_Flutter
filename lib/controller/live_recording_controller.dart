import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/api_exception.dart';
import '../api/recording_api.dart';
import '../api/signaling_client.dart';
import '../model/recording_state.dart';
import '../services/recording_capture.dart';
import '../services/recording_service.dart';
import '../services/room_session_service.dart';
import 'recording_controller.dart';

export '../model/recording_state.dart';

/// Một lần bấm ghi. Giữ quyền sở hữu tệp độc lập với màn hình và phiên
/// đăng nhập hiện tại trong lúc bộ mã hóa hoàn tất MP4.
final class _Take {
  _Take(this.api, this.owner);
  final RecordingApi api;
  final int owner;
  RecordingDraft? draft;
  Future<void>? nativeWork;
  bool announced = false;
  bool authorized = false;
  bool started = false;
  bool paused = false;
}

/// Trạng thái phòng do máy chủ xác nhận. Chỉ bấm Bắt đầu trên máy này
/// mới tạo bản ghi cục bộ, kể cả khi nhận lại trạng thái sau RESUME_ROOM.
final class LiveRecordingController extends ChangeNotifier
    with WidgetsBindingObserver {
  LiveRecordingController(
    this._room, {
    required this._capture,
    required this._library,
  }) {
    _room.addListener(_roomChanged);
    _library.addListener(_accountChanged);
    WidgetsBinding.instance.addObserver(this);
    _failures = _capture.failures.listen((message) {
      unawaited(_finish(reason: message));
    });
    _roomChanged();
  }

  final RoomSessionService _room;
  final RecordingCapture _capture;
  final RecordingController _library;
  late final StreamSubscription<String> _failures;
  final Stopwatch _clock = Stopwatch();
  StreamSubscription<SignalEvent>? _events;
  RecordingApi? _api;
  String? _self;
  RecordingState? _state;
  _Take? _take;
  Object? _operation;
  Future<bool>? _finishing;
  String? _error, _message;
  bool _disposed = false;

  bool get supported => _capture.supported;
  bool get ready => _api != null && _state != null;
  bool get busy => _operation != null || _finishing != null;
  bool get recording => _take?.started == true;
  bool get paused => _take?.paused == true;
  bool get isHost => _room.isHost;
  bool get canRecord => ready && (isHost || _state!.allowed.contains(_self));
  bool get requested => _state?.requested.contains(_self) == true;
  RecordingState? get state => _state;
  String? get error => _error;
  String? get message => _message;
  Duration get elapsed => _clock.elapsed;

  bool get _serverRecording =>
      _state != null &&
      (_state!.active.contains(_self) || _state!.paused.contains(_self));

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _accountChanged() {
    final take = _take;
    if (take != null && take.owner != _library.activeUserId) {
      unawaited(finish());
    }
  }

  void _roomChanged() {
    final roomId = _room.phase == RoomSessionPhase.joined
        ? _room.room?.roomId
        : null;
    if (roomId == _api?.roomId && _self == _room.selfParticipantId) {
      _enforcePermission();
      _publish();
      return;
    }
    _detach();
    unawaited(finish());
    if (roomId == null) {
      _publish();
      return;
    }
    _self = _room.selfParticipantId;
    final api = _api = RecordingApi(_room.signal, roomId);
    _events = api.onChanged((next) => _accept(api, next), () {
      if (api != _api) return;
      _state = null;
      _publish();
      unawaited(_finish(reason: 'Không xác minh được quyền ghi hình.'));
      unawaited(sync());
    });
    unawaited(sync());
  }

  void _detach() {
    unawaited(_events?.cancel());
    _events = null;
    _api = null;
    _self = null;
    _operation = null;
    _state = null;
  }

  void _accept(RecordingApi api, RecordingState next) {
    if (api != _api || next.revision <= (_state?.revision ?? -1)) return;
    _state = next;
    _enforcePermission();
    _publish();
  }

  void _enforcePermission() {
    final take = _take;
    if (take == null) return;
    if (!canRecord ||
        take.authorized && !_serverRecording ||
        take.authorized && !take.paused && _state!.paused.contains(_self)) {
      unawaited(
        _finish(
          reason: 'Quyền ghi hình đã thay đổi. Ứng dụng đã dừng ghi.',
          notifyServer: _serverRecording,
        ),
      );
    }
  }

  /// Mỗi lệnh chỉ được xử lý trong đúng lần tham gia phòng đã gửi nó.
  Future<bool> _run(
    Future<void> Function(RecordingApi) command, {
    bool syncing = false,
  }) async {
    final api = _api;
    if (api == null || _operation != null || (!syncing && _finishing != null)) {
      return false;
    }
    final token = _operation = Object();
    _error = null;
    _message = null;
    _publish();
    try {
      await command(api);
      return token == _operation;
    } catch (e) {
      if (token == _operation) _error = _describe(e);
      return false;
    } finally {
      if (token == _operation) {
        _operation = null;
        _publish();
      }
    }
  }

  Future<bool> sync() => _run((api) async {
    _accept(api, await api.sync());
    // Máy chủ có thể giữ cờ paused khi kết nối bị gián đoạn. Không
    // được bật lại capture hoặc để thành viên khác thấy cờ ghi cũ.
    if (_api == api && _take == null && _serverRecording) {
      _accept(api, await api.stop());
    }
  }, syncing: true);

  Future<bool> requestPermission() async {
    if (!ready || canRecord || requested || !supported) return false;
    return _run((api) async {
      _accept(api, await api.requestPermission());
    });
  }

  Future<bool> setCatchUp(bool allowed) async {
    if (!isHost || state?.catchUpEpoch == null) return false;
    final ok = await _run(
      (api) async => _accept(api, await api.setCatchUp(allowed)),
    );
    if (!ok && !_disposed && _api != null) await sync();
    return ok;
  }

  Future<bool> setPermission(String participantId, bool allowed) async {
    if (!ready ||
        !isHost ||
        !_room.otherParticipants.any((p) => p.participantId == participantId)) {
      return false;
    }
    return _run((api) async {
      _accept(api, await api.setPermission(participantId, allowed));
    });
  }

  Future<bool> start() async {
    final room = _room.room;
    final owner = _library.activeUserId;
    if (!supported || !canRecord || _take != null || room == null) return false;
    if (owner == null) {
      _error = 'Hãy đăng nhập để lưu bản ghi.';
      _publish();
      return false;
    }
    return _run((api) async {
      final take = _take = _Take(api, owner);
      _clock.reset();
      try {
        final draft = await _library.prepareCapture(
          meetingName: room.name,
          meetingId: room.roomId,
        );
        if (_take != take) {
          await draft.discard();
          return;
        }
        take.draft = draft;
        take.announced = true;
        try {
          _accept(api, await api.start());
        } on ApiException catch (e) {
          // Timeout hoặc ACK hỏng không chứng minh là máy chủ chưa ghi nhận.
          take.announced =
              _serverRecording ||
              e.code == 'TIMEOUT' ||
              e.code == 'INVALID_RESPONSE';
          rethrow;
        }
        if (_take != take) return;
        if (!canRecord || !_state!.active.contains(_self)) {
          throw const ApiException('RECORDING_FORBIDDEN');
        }
        take.authorized = true;
        await _native(take, () => _capture.start(draft.path));
        if (_take != take) return;
        take.started = true;
        _clock.start();
      } catch (e) {
        if (_take == take) await _finish(reason: _describe(e));
        rethrow;
      }
    });
  }

  Future<bool> pause() => _setPaused(true);
  Future<bool> resume() => _setPaused(false);

  Future<bool> _setPaused(bool value) async {
    final take = _take;
    if (take == null || !take.started || take.paused == value || !canRecord) {
      return false;
    }
    return _run((api) async {
      try {
        // Tạm dừng cục bộ trước khi báo máy chủ. Chỉ tiếp tục sau ACK.
        if (value) {
          await _native(take, _capture.pause);
          if (_take != take) return;
          _clock.stop();
          take.paused = true;
          _accept(api, await api.pause());
        } else {
          _accept(api, await api.resume());
        }
        if (_take != take) return;
        final members = value ? _state!.paused : _state!.active;
        if (!members.contains(_self)) {
          throw const ApiException('RECORDING_NOT_STARTED');
        }
        if (!value) {
          await _native(take, _capture.resume);
          if (_take != take) return;
          take.paused = false;
          _clock.start();
        }
      } catch (e) {
        if (_take == take) await _finish(reason: _describe(e));
        rethrow;
      }
    });
  }

  // stop() phải chờ thao tác native đang chạy, nhưng không phụ thuộc vào
  // ACK WSS khi người dùng rời phòng hoặc bị thu hồi quyền.
  Future<void> _native(_Take take, Future<void> Function() command) {
    final done = Completer<void>();
    take.nativeWork = done.future;
    return Future.sync(command).whenComplete(done.complete);
  }

  Future<bool> stop() => _finish();

  Future<void> finish() async {
    await _finish();
  }

  Future<bool> _finish({String? reason, bool notifyServer = true}) {
    final pending = _finishing;
    if (pending != null) return pending;
    final take = _take;
    if (take == null) return Future.value(false);
    _take = null;
    _operation = null;
    _clock.stop();
    _error = reason;
    _message = null;
    final result = _finishing = _finalize(take, notifyServer).whenComplete(() {
      _finishing = null;
      _publish();
    });
    _publish();
    return result;
  }

  Future<void> _stopServer(RecordingApi api) async {
    try {
      _accept(api, await api.stop());
    } catch (_) {
      if (_api == api) {
        _error ??= 'Chưa xác nhận dừng ghi với máy chủ. Hãy đồng bộ lại.';
      }
    }
  }

  Future<bool> _finalize(_Take take, bool notifyServer) async {
    final draft = take.draft;
    final server = notifyServer && take.announced && _api == take.api
        ? _stopServer(take.api)
        : Future<void>.value();
    try {
      if (take.nativeWork != null) {
        await take.nativeWork;
        await _capture.stop();
      }
      if (draft == null) return false;
      if (!take.started) {
        await draft.discard();
        return false;
      }
      await draft.complete();
      _message = 'Đã lưu video vào Bản ghi.';
      return true;
    } catch (e) {
      await draft?.discard();
      _error = e is RecordingException
          ? e.message
          : 'Không thể hoàn tất tệp ghi hình.';
      return false;
    } finally {
      await server;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(finish());
    }
  }

  static String _describe(Object error) {
    if (error is RecordingException) return error.message;
    return switch (error is ApiException ? error.code : '') {
      'HOST_REQUIRED' => 'Chỉ chủ phòng có thể cấp quyền ghi hình.',
      'RECORDING_FORBIDDEN' => 'Bạn chưa được phép ghi hình cuộc họp.',
      'RECORDING_NOT_STARTED' => 'Phiên ghi hình đã kết thúc.',
      'PARTICIPANT_NOT_FOUND' => 'Thành viên đã rời phòng.',
      'CONNECTION_CLOSED' ||
      'TIMEOUT' => 'Kết nối bị gián đoạn. Hãy đồng bộ lại.',
      'RATE_LIMIT' => 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.',
      'INVALID_RESPONSE' =>
        'Không đọc được trạng thái ghi hình. Hãy đồng bộ lại.',
      _ => 'Không thể ghi hình. Kiểm tra thiết bị và dung lượng trống.',
    };
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _room.removeListener(_roomChanged);
    _library.removeListener(_accountChanged);
    unawaited(_failures.cancel());
    unawaited(finish());
    _detach();
    super.dispose();
  }
}
