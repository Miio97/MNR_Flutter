import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/meeting_api.dart';
import '../api/media_api.dart';
import '../api/signaling_client.dart';
import '../model/participant.dart';
import '../model/room.dart';
import '../services/camera_service.dart';
import '../services/session_service.dart';
import '../services/webrtc_service.dart';
import 'effect_controller.dart';

/// One owner for a preview or a real video room. No demo state is used here.
final class MediaController extends ChangeNotifier with WidgetsBindingObserver {
  MediaController(
    this.effects, {
    this.room,
    CameraService Function(void Function(CameraMessage))? createCamera,
    MeetingApi? meeting,
    MediaApi? media,
  }) {
    camera = (createCamera ?? CameraService.new)(_message);
    if (room != null) {
      _rtc = WebRtcService(
        camera,
        media ?? MediaApi(session.signal, room!.roomId),
      );
      _meeting = meeting ?? MeetingApi(session);
      _events = session.signal.events.listen(_event);
      _states = session.signal.states.listen(_connection);
    }
    _user = session.user?.id;
    session.addListener(_identity);
    effects.addListener(_configure);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }
  final EffectController effects;
  final RoomPreview? room;
  SessionService get session => effects.session!;
  late final CameraService camera;
  late final WebRtcService _rtc;
  late final MeetingApi _meeting;
  StreamSubscription<SignalEvent>? _events;
  StreamSubscription<ServerConnectionState>? _states;
  int? _user;
  String? self, error;
  Room? snapshot;
  Timer? _approval, _slider;
  bool _closed = false,
      _disposed = false,
      _front = true,
      _want = false,
      _recovering = false;
  int _generation = 0, _edit = -1;
  bool enabled = false,
      starting = false,
      configured = false,
      joining = false,
      waiting = false,
      published = false;
  bool get joined => self != null;
  bool get closed => _closed;
  bool get preview => room == null;
  Participant? get me =>
      snapshot?.participants.where((p) => p.participantId == self).firstOrNull;
  bool _allowed = true;
  bool get allowed => _allowed;
  bool get canStart =>
      configured &&
      !effects.restoring &&
      !starting &&
      !_recovering &&
      !joining &&
      !waiting;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _identity() {
    if (session.user?.id != _user) _finish();
  }

  Future<void> _open() async {
    try {
      await camera.open();
      _notify();
    } catch (_) {
      _fail('Thiết bị không mở được WebView camera.');
    }
  }

  void _fail(String text) {
    error = text;
    _notify();
  }

  void _configure() {
    if (_closed ||
        !camera.ready ||
        effects.restoring ||
        _edit == effects.edit) {
      return;
    }
    _edit = effects.edit;
    if (effects.choiceError != null && _want) {
      unawaited(stop());
      error = effects.choiceError;
    }
    _slider?.cancel();
    _slider = Timer(const Duration(milliseconds: 80), () {
      if (!_closed) {
        camera.resetImages();
        unawaited(
          camera.send(
            'recipe',
            effects.recipe(preview: preview, asset: camera.imageUrl),
          ),
        );
      }
    });
  }

  void _permission(bool value) {
    _allowed = value;
    unawaited(camera.send('allowed', value));
  }

  void _message(CameraMessage m) {
    if (_closed) return;
    switch (m['event']) {
      case 'ready':
        _permission(true);
        _configure();
      case 'configured':
        configured = true;
      case 'camera':
        if (!_want) return;
        starting = false;
        enabled = true;
      case 'published':
        if (_want && joined) published = true;
      case 'signal':
        if (joined) unawaited(_rtc.signal(m));
      case 'error':
        final code = m['code'];
        if (code != 'VISION' && code != 'RECEIVE') unawaited(stop());
        error = switch (code) {
          'VISION' =>
            'Không tải được bộ nhận diện. Hãy thử tắt hình nền hoặc nhãn dán.',
          'DENIED' => 'Cần cấp quyền camera trong Cài đặt để xem trước.',
          'VIDEO' =>
            'Không phát được video. Kiểm tra kết nối rồi bật lại camera.',
          'RECEIVE' => 'Không nhận được video của thành viên.',
          'RECIPE' => 'Không áp dụng được hiệu ứng. Hãy đặt lại lựa chọn.',
          'ENGINE' => 'Không tải được trình xử lý camera.',
          _ => 'Không mở được camera. Kiểm tra quyền và WebView.',
        };
    }
    _notify();
  }

  Future<void> start() async {
    if (!canStart || _closed) return;
    starting = _want = true;
    error = null;
    _notify();
    try {
      if (joined) {
        if (!_rtc.active) {
          await _rtc.join(self!, snapshot!.roomType == 'PERSONAL', true);
        }
        if (!_want || _closed) return;
        await _media(true);
        if (!_want || _closed) return;
        _rtc.sending = true;
      }
      await camera.start(_front);
    } catch (_) {
      await stop();
      _fail('Không thể bật camera. Hãy thử lại.');
    }
  }

  Future<void> flip() async {
    if (!enabled) return;
    _front = !_front;
    await stop();
    if (!_closed) await start();
  }

  Future<void> stop({bool server = true}) async {
    final wasOn = _want;
    enabled = starting = published = _want = false;
    if (!preview) _rtc.sending = false;
    unawaited(camera.send('stop'));
    _notify();
    if (wasOn && server && joined && session.signal.connected) {
      try {
        await _rtc.api.send('VIDEO_STOP');
      } catch (_) {}
      if (!_closed && !_want) {
        try {
          await _media(false);
        } catch (_) {}
      }
    }
  }

  Future<void> _media(bool on) async {
    final body = await _meeting.request(room!.roomId, 'SET_MEDIA_STATE', {
      'mic': false,
      'camera': on,
      'share': false,
    }, 'ROOM_SNAPSHOT');
    _snapshotBody(body);
  }

  void _snapshotBody(CameraMessage body) {
    if (body['room'] is CameraMessage) {
      _snapshot(Room.fromJson(body['room']));
    } else if (body['delta'] != null) {
      unawaited(_refresh());
    }
  }

  void _snapshot(Room next) {
    if (_closed ||
        next.roomId != room?.roomId ||
        next.revision < (snapshot?.revision ?? -1)) {
      return;
    }
    snapshot = next;
    _permission(me?.canUseStickers ?? false);
    _notify();
  }

  bool _syncing = false, _queued = false;
  Future<void> _refresh() async {
    if (_syncing) {
      _queued = true;
      return;
    }
    _syncing = true;
    try {
      final body = await _meeting.request(
        room!.roomId,
        'GET_ROOM',
        {},
        'ROOM_SNAPSHOT',
      );
      if (joined && !_recovering && !_queued) _snapshotBody(body);
    } catch (_) {
      _permission(false);
      _fail('Chưa xác minh được quyền nhãn dán.');
    } finally {
      _syncing = false;
      if (_queued && !_closed && !_recovering) {
        _queued = false;
        unawaited(_refresh());
      }
    }
  }

  Future<void> setStickers(String id, bool granted) async {
    if (me?.isHost != true) return;
    try {
      final reply = await _meeting.request(room!.roomId, 'SET_STICKERS', {
        'targetParticipantId': id,
        'allowed': granted,
      }, 'ROOM_SNAPSHOT');
      _snapshotBody(reply);
    } catch (_) {
      _fail('Không thay đổi được quyền nhãn dán.');
    }
  }

  Future<void> enter(
    String pin, {
    bool status = false,
    bool resume = false,
  }) async {
    if (_closed || joining || (!resume && joined) || preview) return;
    final generation = ++_generation;
    joining = true;
    error = null;
    _notify();
    try {
      final reply = await _meeting.enter(
        room!,
        pin,
        enabled,
        status: status,
        resume: resume ? self : null,
      );
      if (generation != _generation || _closed) return;
      waiting = _recovering = false;
      _approval?.cancel();
      self = reply.selfParticipantId;
      _snapshot(reply.room);
      await _rtc.join(self!, reply.room.roomType == 'PERSONAL', enabled);
    } catch (e) {
      if (_closed || generation != _generation) return;
      if (e is ApiException && e.code == 'APPROVAL_PENDING') {
        waiting = true;
        _approval?.cancel();
        _approval = Timer(
          const Duration(seconds: 8),
          () => enter('', status: true),
        );
      } else if (resume && _recovering) {
        _finish();
      } else if (joined) {
        await stop();
        error = 'Đã vào phòng. Kết nối video lỗi, hãy bật lại camera.';
      } else {
        waiting = false;
        error = 'Không được vào phòng. Kiểm tra mã, quyền hoặc kết nối.';
      }
    } finally {
      if (generation == _generation) {
        joining = false;
        _notify();
      }
    }
  }

  void _connection(ServerConnectionState s) {
    if (_closed || (!joined && !waiting && !joining)) return;
    if (s == ServerConnectionState.connected) {
      if (_recovering) unawaited(enter('', resume: joined, status: waiting));
    } else if (!_recovering) {
      _generation++;
      _queued = false;
      joining = false;
      _recovering = joined || waiting;
      _approval?.cancel();
      unawaited(stop(server: false));
      _rtc.reset();
      _permission(false);
      _fail('Mất kết nối. Bật lại camera sau khi vào lại phòng.');
    }
  }

  void _event(SignalEvent e) =>
      handleRoomEvent(e.type, e.roomId, e.revision, e.body);

  void handleRoomEvent(
    String type,
    String? roomId,
    int? revision,
    CameraMessage body,
  ) {
    if (_closed || room == null || roomId != room?.roomId) return;
    if (type == 'ADMISSION_DECISION' && waiting) {
      unawaited(_ack(body['decisionId']));
      return;
    }
    if (type == 'ROOM_CLOSED' || type == 'ROOM_LEFT') {
      _finish();
      return;
    }
    if (!joined || _recovering) return;
    if (type == 'PUBLISH_STOPPED' &&
        body['participantId'] == self &&
        body['kind'] == 'VIDEO') {
      unawaited(stop(server: false));
      _fail('Chủ phòng đã tắt camera của bạn.');
    }
    if (type == 'MEDIA_SOURCES') _rtc.sources(body);
    if (type == 'DIRECT_ANSWER') unawaited(camera.send('answer', body));
    if (type == 'DIRECT_RESET') {
      _rtc.reset();
      unawaited(stop(server: false));
      _fail('Đường truyền đã đặt lại. Hãy bật lại camera.');
    }
    if (body['delta'] != null || type == 'ROOM_STATE') {
      if (revision != null && revision <= (snapshot?.revision ?? -1)) {
        return;
      }
      if ((revision ?? 0) > (snapshot?.revision ?? 0) + 1 ||
          body['delta']?['member']?['participantId'] == self ||
          body['delta']?['host'] != null) {
        _permission(false);
        _notify();
      }
      unawaited(_refresh());
    } else if (type == 'ROOM_SNAPSHOT') {
      _snapshotBody(body);
    }
  }

  Future<void> _ack(Object? id) async {
    try {
      await _meeting.request(room!.roomId, 'ADMISSION_ACK', {
        'decisionId': id,
      }, 'ADMISSION_ACK');
    } catch (_) {}
    if (waiting) await enter('', status: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(stop());
    }
  }

  Future<bool> leave({String? successor}) async {
    if (_closed) return true;
    if (joined || waiting || joining) {
      try {
        await stop();
        await _meeting.request(room!.roomId, 'LEAVE_ROOM', {
          if (successor != null) ...{
            'closeRoom': false,
            'successorParticipantId': successor,
          },
        }, 'ROOM_LEFT');
      } catch (_) {
        if (!_closed && session.signal.connected) {
          _fail('Chưa rời được phòng. Hãy thử lại.');
          return false;
        }
      }
    }
    _finish();
    return true;
  }

  void _finish() {
    if (_closed) return;
    _closed = true;
    _generation++;
    _approval?.cancel();
    _slider?.cancel();
    if (!preview) _rtc.reset();
    camera.dispose();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _finish();
    _events?.cancel();
    _states?.cancel();
    session.removeListener(_identity);
    effects.removeListener(_configure);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
