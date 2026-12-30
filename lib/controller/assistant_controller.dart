import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../model/assistant_settings.dart';
import '../model/message.dart';
import '../services/assistant_audio.dart';
import '../services/assistant_rules.dart';
import '../services/storage_service.dart';
import '../services/room_session_service.dart';
import 'chat_controller.dart';
import 'collaboration_controller.dart';
import 'media_controller.dart';
import 'live_recording_controller.dart';

final class AssistantController extends ChangeNotifier
    with WidgetsBindingObserver {
  AssistantController(
    this.room,
    this.media,
    this.chat,
    this.recording, {
    required this.interactions,
    bool? audioEnabled,
  }) {
    audio = AssistantAudio(_speech, enabled: audioEnabled);
    WidgetsBinding.instance.addObserver(this);
    chat.onLiveMessage = onMessage;
    media.camera.onVision = onVision;
    interactions.addListener(_handChanged);
    room.addListener(_roomChanged);
    room.session.addListener(_roomChanged);
    recording?.addListener(_recording);
    media.addListener(_media);
    _roomChanged();
    unawaited(_load());
  }
  final RoomSessionService room;
  final MediaController media;
  final ChatController chat;
  final CollaborationController interactions;
  final LiveRecordingController? recording;
  late final AssistantAudio audio;
  late final _account = room.session.user?.id;
  late final _roomId = room.room?.roomId;
  late final _self = room.selfParticipantId;
  final inbox = QuestionInbox();
  final vision = VisionRules();
  final _clock = Stopwatch()..start();
  int get now => _clock.elapsedMilliseconds;
  AssistantSettings settings = AssistantSettings();
  bool loaded = false, _active = true, _ended = false, _online = false;
  int _lastName = -15000, _lastShare = -30000;
  bool raised = false, record = false;
  Timer? _expire, _unhide, _lost, _watchdog;
  Future<void> _writes = Future.value();
  int _latestWrite = 0;
  int? _epoch;
  bool _verified = false;
  bool get allowed => _online && _verified && _epoch?.isOdd == true;
  bool get verified => _online && _verified;
  bool get hidden => inbox.hidden(now);
  bool get ended => _ended;
  String? alert;
  bool offerShare = false, offerStop = false;
  bool get canShare =>
      _online &&
      !media.sharing &&
      !media.shareStarting &&
      !media.sharingPublished;
  bool _watch = false;
  bool _pausedShare = false;

  void _emit() {
    if (!_ended) notifyListeners();
  }

  Future<void> _load() async {
    final uid = _account;
    if (_ended || uid == null) return;
    try {
      final raw = await room.session.storage.readSetting(
        uid,
        UserSetting.assistant,
      );
      if (_ended) return;
      settings = AssistantSettings.decode(raw);
    } catch (_) {
      if (!_ended) notice('Không đọc được tùy chọn. Đang dùng mặc định.');
    }
    if (_ended) return;
    loaded = true;
    _media();
    _emit();
  }

  Future<void> save() async {
    if (_ended || !loaded || _account == null) return;
    settings.absence = settings.absence.clamp(6, 120);
    if (!settings.questions) {
      inbox.items.clear();
      hide(null);
    }
    if (!settings.gesture && (vision.owned || vision.pending)) vision.manual();
    if (!settings.privacy) vision.keep();
    if (!settings.share && (offerShare || offerStop)) dismiss();
    _media();
    _emit();
    final version = ++_latestWrite;
    final prefs = room.session.storage;
    final value = settings.encode();
    _writes = _writes.then((_) async {
      if (version != _latestWrite) return;
      try {
        await prefs.saveSetting(_account, UserSetting.assistant, value);
      } catch (_) {
        if (!_ended) notice('Thay đổi chỉ áp dụng cho cuộc họp này.');
      }
    });
    await _writes;
  }

  void _roomChanged() {
    if (_ended) return;
    if (_account == null ||
        room.session.user?.id != _account ||
        _roomId == null ||
        _roomId != room.room?.roomId ||
        _self == null ||
        room.selfParticipantId != _self ||
        ![
          RoomSessionPhase.joined,
          RoomSessionPhase.reconnecting,
        ].contains(room.phase)) {
      _end();
      return;
    }
    final connected = room.phase == RoomSessionPhase.joined;
    if (_online != connected) {
      _online = connected;
      vision.resetSamples();
      if (!connected) vision.manual();
      _lost?.cancel();
      if (connected) {
        _handChanged();
      } else {
        raised = false;
        _verified = false;
        dismiss();
        _lost = Timer(const Duration(minutes: 2), _end);
      }
    }
    _recording();
    _media();
  }

  void _recording() {
    if (_ended) return;
    if (room.phase != RoomSessionPhase.joined || !_online) {
      _verified = false;
    } else {
      final state = recording?.state;
      final next = state?.catchUpEpoch;
      if (_epoch != next && (state != null || _verified)) {
        final previous = _epoch;
        _epoch = next;
        record = false;
        audio.clear();
        if (previous != null || next?.isOdd == true) {
          notice(
            next?.isOdd == true
                ? 'Chủ phòng cho phép nghe bù. Chỉ lưu khi bạn bật.'
                : 'Đã thu hồi nghe bù và xóa âm thanh tạm.',
          );
        }
      }
      _verified = next != null;
    }
    _audio();
    _emit();
  }

  Future<void> policy(bool v) async {
    if (_ended || !verified || !room.isHost) return;
    if (await recording?.setCatchUp(v) != true && !_ended) {
      notice('Chưa đổi được quyền nghe bù. Hãy kiểm tra lại.');
    }
  }

  void store(bool v) {
    if (!allowed || _ended) return;
    record = v;
    audio.error = null;
    _audio();
    _emit();
  }

  void erase() {
    record = false;
    audio.clear();
    _audio();
    _emit();
  }

  void _audio() {
    if (_ended) return;
    audio.update(
      media,
      self: _self!,
      speech: settings.speech && (settings.names || settings.share),
      online:
          _active &&
          _online &&
          room.phase == RoomSessionPhase.joined &&
          (_verified || _epoch == null),
      record: record,
      permitted: allowed,
      epoch: _epoch ?? 0,
    );
  }

  void _handChanged() {
    if (_ended || !_online || _self == null) return;
    final value = interactions.raised(_self);
    if (value == raised) return;
    vision.confirmed(value);
    raised = value;
    _emit();
  }

  Future<void> hand(bool value, {bool manual = true}) async {
    if (_ended ||
        !_online ||
        _self == null ||
        interactions.raised(_self) == value) {
      return;
    }
    if (manual) vision.manual();
    await interactions.toggle();
    if (!_ended && vision.pending && !raised) vision.manual();
  }

  void _media() {
    if (_ended) return;
    if (offerShare && !canShare || offerStop && !media.sharingPublished) {
      dismiss();
    }
    final enabled = _active && _online && media.cameraEnabled;
    final face = enabled && settings.privacy,
        palm = enabled && settings.gesture;
    if (!enabled || !face && !palm) {
      vision.resetSamples();
      _watchdog?.cancel();
      _watch = false;
    } else if (!_watch) {
      _watch = true;
      _waitFrame();
    }
    unawaited(
      media.camera.observeVision(face, palm).catchError((Object _) {
        if (!_ended) notice('Chưa nhận được hình ảnh từ camera.');
      }),
    );
    _audio();
  }

  void _waitFrame() {
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(milliseconds: 1050), () {
      vision.resetSamples();
      _emit();
    });
  }

  void onVision(int ms, bool face, double palm) {
    if (_ended || !_watch || !_active || !_online || !media.cameraEnabled) {
      return;
    }
    _waitFrame();
    final before = vision.remaining;
    final decision = vision.sample(
      ms,
      face: face,
      palm: palm,
      seconds: settings.absence,
      raised: raised,
      gestures: settings.gesture && interactions.canApplyGesture,
      privacy: settings.privacy,
    );
    if (before != vision.remaining) _emit();
    if (decision.hand case final value?) unawaited(hand(value, manual: false));
    if (decision.stop && media.cameraEnabled) {
      unawaited(media.stop());
      notice('Đã tắt camera vì không thấy khuôn mặt.');
    }
  }

  void keep() {
    vision.keep();
    _emit();
  }

  void hide(int? minutes) {
    _unhide?.cancel();
    inbox.hiddenUntil = minutes == null
        ? null
        : minutes == 0
        ? 1 << 53
        : now + minutes * 60000;
    if (minutes != null && minutes > 0) {
      _unhide = Timer(Duration(minutes: minutes), () => hide(null));
    }
    _emit();
  }

  void resolve(int id) {
    inbox.items.removeWhere((m) => m.id == id);
    _emit();
  }

  void onMessage(Message msg) {
    if (!_online ||
        !loaded ||
        _ended ||
        msg.userId == _account ||
        msg.userId <= 0 ||
        !inbox.first(msg.id)) {
      return;
    }
    if (settings.questions && AssistantRules.question(msg.content)) {
      inbox.add(msg);
      audio.mark('Câu hỏi');
      _emit();
    }
    _text(msg.content, false, false);
  }

  void _speech(bool own, String text) {
    if (_ended ||
        !_active ||
        !_online ||
        !settings.speech ||
        own && (!media.micEnabled || !media.micPublished)) {
      return;
    }
    _text(text, own, true);
  }

  void _text(String text, bool own, bool speech) {
    final user = room.session.user;
    if (user == null) return;
    final aliases = AssistantRules.names(
      [user.displayName, user.username, settings.aliases].join(','),
    );
    final named =
        !own &&
        settings.names &&
        now - _lastName >= 15000 &&
        AssistantRules.mentioned(text, aliases, speech: speech);
    final share =
        settings.share &&
        canShare &&
        now - _lastShare >= 30000 &&
        AssistantRules.share(text, own: own);
    if (named) {
      _lastName = now;
      audio.mark('Gọi tên');
      if (settings.sound && _active) {
        unawaited(SystemSound.play(SystemSoundType.click));
      }
    }
    if (share) _lastShare = now;
    if (named || share) {
      notice(
        [
          if (named) 'Có người gọi tên bạn.',
          if (share) 'Bạn chưa chia sẻ màn hình.',
        ].join(' '),
        share: share,
      );
    }
  }

  void notice(String text, {bool share = false, bool stop = false}) {
    if (_ended) return;
    _expire?.cancel();
    alert = text;
    offerShare = share;
    offerStop = stop;
    _expire = Timer(Duration(seconds: share || stop ? 12 : 6), dismiss);
    _emit();
  }

  void dismiss() {
    _expire?.cancel();
    alert = null;
    offerStop = offerShare = false;
    _emit();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_ended) return;
    if (state == AppLifecycleState.detached) {
      _end();
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausedShare |= media.sharingPublished;
      _active = false;
      _media();
    } else if (state == AppLifecycleState.resumed) {
      _active = true;
      _media();
      if (_pausedShare && media.sharingPublished && settings.share) {
        notice('Bạn vẫn đang chia sẻ màn hình.', stop: true);
      }
      _pausedShare = false;
    }
  }

  void _end({bool disposing = false}) {
    if (_ended) return;
    _ended = true;
    WidgetsBinding.instance.removeObserver(this);
    room.removeListener(_roomChanged);
    room.session.removeListener(_roomChanged);
    media.removeListener(_media);
    recording?.removeListener(_recording);
    if (chat.onLiveMessage == onMessage) chat.onLiveMessage = null;
    if (media.camera.onVision == onVision) {
      media.camera.onVision = null;
      unawaited(
        media.camera.observeVision(false, false).catchError((Object _) {}),
      );
    }
    interactions.removeListener(_handChanged);
    for (final t in [_expire, _unhide, _watchdog, _lost]) {
      t?.cancel();
    }
    _clock.stop();
    inbox.clear();
    raised = false;
    vision.resetSamples();
    alert = null;
    record = false;
    _online = false;
    audio.shutdown();
    if (!disposing) notifyListeners();
  }

  @override
  void dispose() {
    _end(disposing: true);
    audio.dispose();
    super.dispose();
  }
}
