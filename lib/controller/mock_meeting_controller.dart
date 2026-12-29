import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/notification_api.dart';
import '../model/participant.dart';
import '../model/room.dart';
import '../services/room_session_service.dart';
import 'collaboration_controller.dart';
import 'game_controller.dart';
import 'live_recording_controller.dart';
import 'media_controller.dart';
import 'room_controller.dart';

part 'mock_meeting_samples.dart';

enum RoomDemo {
  team(RoomType.meeting, 'Họp nhóm', 'Họp thử', '12:48', 8),
  personal(RoomType.personal, 'Cá nhân', 'Trò chuyện cùng Khang', '04:21', 2),
  four(RoomType.social, 'Giải trí', 'Cà phê cuối tuần', '19:06', 4),
  six(RoomType.social, 'Giải trí', 'Cà phê cuối tuần', '19:06', 6),
  nine(RoomType.social, 'Giải trí', 'Cà phê cuối tuần', '19:06', 9),
  twelve(RoomType.social, 'Giải trí', 'Cà phê cuối tuần', '19:06', 12),
  lesson(RoomType.classroom, 'Giảng dạy', 'Thiết kế sản phẩm số', '26:12', 24),
  talk(
    RoomType.webinar,
    'Hội thảo',
    'Tương lai của làm việc từ xa',
    '08:35',
    128,
  );

  const RoomDemo(this.type, this.label, this.title, this.time, this.count);
  final RoomType type;
  final String label, title, time;
  final int count;
  String get name =>
      type == RoomType.social ? 'Giải trí · $count người' : label;
}

enum Scenario {
  normal('Bình thường'),
  alone('Một mình'),
  longName('Tên dài, thiếu ảnh'),
  loading('Đang tải dữ liệu'),
  empty('Chưa có dữ liệu'),
  error('Lỗi tải dữ liệu'),
  disconnected('Mất kết nối'),
  reconnecting('Đang kết nối lại'),
  denied('Quyền thiết bị bị từ chối'),
  waiting('Đang chờ duyệt');

  const Scenario(this.label);
  final String label;
}

enum Panel {
  tools('Công cụ cuộc họp', 'Công cụ để cộng tác và điều phối cuộc họp.'),
  chat('Trò chuyện', 'Mọi người trong phòng đều thấy tin nhắn.'),
  members('Danh sách thành viên', ''),
  waiting(
    'Quản lý phòng chờ',
    'Bạn quyết định ai có thể vào cuộc họp.',
    host: true,
  ),
  reactions('Biểu cảm', 'Gửi biểu cảm mà không làm gián đoạn người đang nói.'),
  share('Chia sẻ màn hình', 'Chọn nội dung mọi người có thể xem.'),
  board('Bảng trắng', 'Vẽ cùng các thành viên trong phòng.'),
  network('Chất lượng mạng', 'Số liệu WebRTC đo trên thiết bị này.'),
  files('Chia sẻ tài liệu', 'Tệp mẫu chỉ hiển thị trên thiết bị này.'),
  effects('Hiệu ứng camera', 'Tinh chỉnh hình ảnh của bạn khi bật camera.'),
  background('Hình nền ảo', 'Chọn phông nền hiển thị phía sau bạn.'),
  stickers('Nhãn dán', 'Thêm nhãn dán nổi lên khung hình của bạn.'),
  record('Ghi hình', 'Ghi hình và âm thanh cuộc họp vào thiết bị này.'),
  info('Thông tin phòng', 'Thông tin để chia sẻ với người tham gia.'),
  settings(
    'Cài đặt cuộc họp',
    'Quản lý quyền truy cập và nội dung cuộc họp.',
    host: true,
  ),
  invite(
    'Mời thành viên',
    'Mời thêm người vào cuộc họp đang diễn ra.',
    host: true,
  ),
  leave(
    'Rời cuộc họp?',
    'Bạn có thể quay lại bằng mã phòng khi cuộc họp còn diễn ra.',
  ),
  approve(
    'Duyệt thành viên',
    'Kiểm tra tên trước khi cho phép họ vào.',
    host: true,
  ),
  rights(
    'Phân quyền',
    'Chọn những thao tác mà người tham gia được phép thực hiện.',
    host: true,
  ),
  mute(
    'Tắt microphone',
    'Quản lý âm thanh của những người trong phòng.',
    host: true,
  ),
  lock(
    'Khóa phòng',
    'Ngăn người mới tham gia, kể cả khi họ có mã phòng.',
    host: true,
  ),
  transfer(
    'Chuyển chủ phòng',
    'Chọn người sẽ nhận quyền quản lý cuộc họp.',
    host: true,
  ),
  remove(
    'Mời ra khỏi phòng?',
    'Người này sẽ rời cuộc gọi ngay sau khi bạn xác nhận.',
    host: true,
  ),
  end(
    'Kết thúc cuộc họp?',
    'Tất cả thành viên sẽ rời phòng. Thao tác này không thể hoàn tác.',
    host: true,
  );

  const Panel(this.title, this.subtitle, {this.host = false});
  final String title, subtitle;
  final bool host;
}

enum MeetingExit { left, ended }

const _people = [
  'Trần Đức Khang',
  '', // Slot 1 is the authenticated user from the JOIN sample.
  'Phạm Hoàng Nam',
  'Nguyễn Linh Chi',
  'Thảo Vy',
  'Gia Tuấn',
  'Thầy Quang',
  'Ngọc Hà',
  'Bảo Trâm',
  'Hải Đăng',
  'Khánh Linh',
  'Anh Vũ',
];

String shortName(String name) =>
    name.split(' ').reversed.take(2).toList().reversed.join(' ');
String portrait(int id) => 'assets/images/meeting/person$id.png';

/// Shared meeting view state. Only previews simulate host actions locally.
class MockMeetingController extends ChangeNotifier {
  MockMeetingController(
    this.demo, {
    bool host = true,
    this.scenario = Scenario.normal,
    this.customTitle,
    this.customCode,
    String? selfDisplayName,
    this.roomSession,
    this.liveMedia,
    this.liveRecording,
  }) : _fallbackSelfName = selfDisplayName,
       game = roomSession == null ? null : GameController(roomSession) {
    if (roomSession != null) {
      interactions = CollaborationController(roomSession!)
        ..addListener(notifyListeners);
      _syncFromLiveSession(notify: false);
      roomSession!.addListener(_onLiveChanged);
      liveMedia?.addListener(_onLiveChanged);
      liveRecording?.addListener(notifyListeners);
    } else {
      final original = _seed.room.participants.single;
      final admission = AdmissionState.fromJson(_admissionSample);
      locked = _seed.room.locked;
      approval = admission.state.room!.approval;
      if (host && demo.type != RoomType.personal) {
        waiting.addAll(admission.state.waiting);
      }
      // Keep the one-person JOIN response intact for the host in the solo demo.
      // Additional people are local layout samples, not returned by ws-join.
      final first = switch (demo.type) {
        RoomType.classroom => 6,
        RoomType.webinar => 7,
        _ => 0,
      };
      final order = <int>{
        first,
        if (demo.type == RoomType.webinar) 11,
        1,
        2,
        3,
        for (int i = 0; i < demo.count; i++) i,
      };
      final ids = scenario == Scenario.alone ? [1] : order.take(demo.count);
      for (final i in ids) {
        if (i == 1) {
          final trimmedSelf = selfDisplayName?.trim();
          members.add(
            Participant.fromJson({
              ...original.toJson(),
              if (trimmedSelf != null && trimmedSelf.isNotEmpty)
                'displayName': trimmedSelf,
              if (!host) 'role': 'MEMBER',
              if (scenario == Scenario.denied)
                'mediaState': _media(mic: false, camera: false).toJson(),
            }),
          );
          userIds[selfId] = selfUserId;
          photos[selfId] = i;
          continue;
        }
        final name = i == first && scenario == Scenario.longName
            ? 'Nguyễn Trần Hoàng Minh Khánh Phương Anh'
            : i < _people.length
            ? _people[i]
            : 'Thành viên ${i + 1}';
        final isHost = !host && i == first;
        userIds['p_layout_$i'] = 100 + i;
        members.add(
          Participant(
            participantId: 'p_layout_$i',
            displayName: name,
            role: isHost ? 'HOST' : 'MEMBER',
            mediaState: _media(
              mic:
                  i == first ||
                  demo.type == RoomType.meeting && (i == 2 || i == 4),
              camera: i < 12 && !(i == first && scenario == Scenario.longName),
            ),
          ),
        );
        if (i < 12 && !(i == first && scenario == Scenario.longName)) {
          photos['p_layout_$i'] = i;
        }
      }
    }
  }
  // Immutable reference snapshot. The mutable roster below belongs to this preview.
  final _seed = RoomJoinReply.fromJson(_joinSample);
  final String? customTitle;
  final String? customCode;
  final RoomSessionService? roomSession;
  final MediaController? liveMedia;
  final LiveRecordingController? liveRecording;
  final GameController? game;
  CollaborationController? interactions;
  final String? _fallbackSelfName;
  String? _liveSelfId;

  bool get isLiveRoom => roomSession != null;
  String get selfId => _liveSelfId ?? _seed.selfParticipantId;
  String get title {
    final liveName = roomSession?.room?.name.trim();
    if (liveName != null && liveName.isNotEmpty) return liveName;
    return (customTitle != null && customTitle!.trim().isNotEmpty)
        ? customTitle!.trim()
        : demo.title;
  }

  String get code {
    final liveCode = roomSession?.room?.joinCode.trim();
    if (liveCode != null && liveCode.isNotEmpty) return liveCode;
    return (customCode != null && customCode!.trim().isNotEmpty)
        ? customCode!.trim()
        : isLiveRoom
        ? ''
        : _seed.room.joinCode;
  }

  void _onLiveChanged() => _syncFromLiveSession(notify: true);

  void _syncFromLiveSession({required bool notify}) {
    final rs = roomSession;
    if (rs == null) return;
    final room = rs.room;
    _liveSelfId = rs.selfParticipantId ?? _seed.selfParticipantId;
    locked = room?.locked ?? false;
    final admission = rs.isHost ? rs.admission?.state : null;
    approval = admission?.room?.approval ?? false;
    waiting
      ..clear()
      ..addAll(admission?.waiting ?? const []);
    final liveList = rs.participants;
    members.clear();
    if (liveList.isNotEmpty) {
      for (final p in liveList) {
        if (p.participantId == _liveSelfId && liveMedia != null) {
          members.add(
            Participant(
              participantId: p.participantId,
              displayName: p.displayName,
              role: p.role,
              stickersAllowed: p.stickersAllowed,
              mediaState: MediaState(
                micRequested: liveMedia!.micEnabled,
                cameraRequested: liveMedia!.cameraEnabled,
                shareRequested: liveMedia!.sharing,
                audioPublishing: p.mediaState.audioPublishing,
                videoPublishing:
                    liveMedia!.published || p.mediaState.videoPublishing,
                sharePublishing: p.mediaState.sharePublishing,
              ),
            ),
          );
        } else {
          members.add(p);
        }
      }
    }
    if (!members.any((p) => p.participantId == selfId)) {
      final fallbackName = _fallbackSelfName?.trim();
      members.insert(
        0,
        Participant(
          participantId: selfId,
          displayName: (fallbackName != null && fallbackName.isNotEmpty)
              ? fallbackName
              : 'Bạn',
          role: rs.isHost ? 'HOST' : 'MEMBER',
          stickersAllowed: true,
          mediaState: _media(
            mic: liveMedia?.micEnabled ?? false,
            camera: liveMedia?.cameraEnabled ?? false,
          ),
        ),
      );
    }
    if (focused != null && !members.any((p) => p.participantId == focused)) {
      focused = null;
    }
    if (notify) notifyListeners();
  }

  RoomInfo get _roomInfo => _seed.room.collaborationRoom!;
  int get selfUserId => _roomInfo.participants.single.userId;
  DateTime get startedAt =>
      roomSession?.room?.collaborationRoom?.createdAt ?? _roomInfo.createdAt;
  String get startTime =>
      startedAt.toLocal().toIso8601String().substring(11, 16);
  final RoomDemo demo;
  Scenario scenario;
  final members = <Participant>[];
  final userIds = <String, int>{};

  // Rebuild both lists from the same roster, including after local host changes.
  RoomJoinReply get join {
    final type = demo.type.name.toUpperCase();
    final currentHost = owner;
    final capacity = demo.type == RoomType.personal ? 2 : _seed.room.capacity;
    final shared = {
      'roomType': type,
      'name': title,
      'capacity': capacity,
      'locked': locked,
    };
    return RoomJoinReply.fromJson({
      'selfParticipantId': selfId,
      'room': {
        ..._seed.room.toJson(),
        if (customCode != null && customCode!.trim().isNotEmpty)
          'joinCode': code,
        ...shared,
        'hostParticipantId': currentHost?.participantId,
        'participants': members.map((p) => p.toJson()).toList(),
        'collaborationRoom': {
          ..._roomInfo.toJson(),
          if (customCode != null && customCode!.trim().isNotEmpty) 'code': code,
          ...shared,
          if (currentHost != null) 'hostId': userIds[currentHost.participantId],
          'people': members.length,
          'participants': [
            for (final p in members)
              {
                'userId': userIds[p.participantId],
                'displayName': p.displayName,
                if (p.isHost) 'role': 'CHU_PHONG',
              },
          ],
        },
      },
    });
  }

  final photos = <String, int>{};
  final waiting = <AdmissionMember>[];
  // Initial member permissions shown on the Figma permissions sheet (2:597).
  final permissions = {Panel.chat, Panel.reactions};
  final blocked = <String>{};
  late bool locked, approval;
  bool muteOnEntry = true, allowUnmute = true, _previewHand = false;
  bool get hand => interactions?.raised(selfId) ?? _previewHand;
  int get otherHands =>
      others.where((p) => interactions?.raised(p.participantId) == true).length;
  void toggleHand() {
    if (interactions case final live?) {
      unawaited(live.toggle());
    } else {
      update(() => _previewHand = !_previewHand);
    }
  }

  int background = 0, effect = 0;
  double intensity = 35;
  String? reaction, stickerIcon;
  bool shareAudio = false, shareAppOnly = false;
  Timer? _reactionTimer;
  String? focused;
  Participant get self => members.firstWhere((p) => p.participantId == selfId);
  bool speaking(Participant p) => isLiveRoom
      ? liveMedia?.monitor?.speaking(p.participantId) == true
      : p == speaker && p.mediaState.micRequested;
  Participant get speaker {
    final primary = liveMedia?.stagePrimary;
    final monitor = liveMedia?.monitor;
    for (final id in [
      focused,
      if (primary != null && monitor?.speaking(primary) == true) primary,
      monitor?.loudest,
      primary,
    ]) {
      if (id == null) continue;
      for (final p in members) {
        if (p.participantId == id) return p;
      }
    }
    return members.first;
  }

  Participant? get owner => members.where((p) => p.isHost).firstOrNull;
  Iterable<Participant> get others =>
      members.where((p) => p.participantId != selfId);
  bool get isHost => roomSession?.isHost ?? self.isHost;
  bool get hasAdmissionView =>
      !isLiveRoom || (isHost && roomSession?.admission?.state.room != null);
  Iterable<Participant> get activeMics => others.where(
    (p) => p.mediaState.micRequested || p.mediaState.audioPublishing,
  );
  bool get sharing => liveMedia?.sharing ?? self.mediaState.shareRequested;
  bool get sharingAudio =>
      liveMedia != null ? liveMedia!.sharingAudio : (sharing && shareAudio);
  bool get sharingAppOnly =>
      liveMedia != null ? liveMedia!.sharingAppOnly : shareAppOnly;
  bool get hasRemoteScreen => liveMedia?.remoteScreen != null;
  bool get hasRemoteScreenAudio => liveMedia?.hasRemoteScreenAudio ?? false;
  Participant? get remoteScreenSharer {
    final sharerId = liveMedia?.remoteScreenSharerId;
    if (sharerId != null) {
      for (final p in others) {
        if (p.participantId == sharerId) return p;
      }
    }
    for (final p in others) {
      if (p.mediaState.sharePublishing || p.mediaState.shareRequested) {
        return p;
      }
    }
    return null;
  }

  bool can(Panel p) {
    if (p == Panel.record) return isLiveRoom;
    if (p == Panel.share && isLiveRoom) return roomSession!.inRoom;
    return isHost ||
        (!p.host &&
            switch (p) {
              Panel.stickers => self.canUseStickers,
              Panel.chat ||
              Panel.reactions ||
              Panel.share => permissions.contains(p),
              _ => true,
            });
  }

  static MediaState _media({
    required bool mic,
    required bool camera,
    bool share = false,
  }) => MediaState(
    micRequested: mic,
    cameraRequested: camera,
    shareRequested: share,
    audioPublishing: false,
    videoPublishing: false,
    sharePublishing: false,
  );
  void continuePreview() => update(() {
    scenario = scenario == Scenario.disconnected
        ? Scenario.reconnecting
        : Scenario.normal;
  });

  void update(VoidCallback edit) {
    edit();
    notifyListeners();
  }

  void select(Participant p) => update(
    () => focused = focused == p.participantId ? null : p.participantId,
  );
  void media({bool? mic, bool? camera, bool? share}) {
    if (scenario == Scenario.denied && (mic == true || camera == true)) return;
    if (!isHost && mic == true && !allowUnmute ||
        share == true && !can(Panel.share)) {
      return;
    }
    if (share != null && liveMedia != null) {
      unawaited(
        share
            ? liveMedia!.startSharing(
                appOnly: shareAppOnly,
                shareAudio: shareAudio,
              )
            : liveMedia!.stopSharing(),
      );
      return;
    }
    final old = self.mediaState;
    update(
      () => _replace(
        self,
        media: _media(
          mic: mic ?? old.micRequested,
          camera: camera ?? old.cameraRequested,
          share: share ?? old.shareRequested,
        ),
      ),
    );
  }

  Future<ScreenShareOutcome> startLiveShare({
    required bool appOnly,
    required bool shareAudio,
  }) async {
    if (!can(Panel.share)) return ScreenShareOutcome.cancelled;
    shareAppOnly = appOnly;
    this.shareAudio = shareAudio;
    final live = liveMedia;
    if (live == null) {
      media(share: true);
      return ScreenShareOutcome.started;
    }
    return live.startSharing(appOnly: appOnly, shareAudio: shareAudio);
  }

  Future<void> stopLiveScreenAudio() async {
    final live = liveMedia;
    if (live == null) {
      update(() => shareAudio = false);
      return;
    }
    await live.stopScreenAudio();
  }

  void _replace(
    Participant p, {
    MediaState? media,
    String? role,
    bool? stickers,
  }) {
    members[members.indexOf(p)] = Participant(
      participantId: p.participantId,
      displayName: p.displayName,
      role: role ?? p.role,
      mediaState: media ?? p.mediaState,
      stickersAllowed: stickers ?? p.stickersAllowed,
    );
  }

  void managePreviewMember(
    Participant p, {
    bool? stickers,
    bool stopVideo = false,
  }) {
    if (isLiveRoom || !isHost || !others.contains(p)) return;
    update(
      () => _replace(
        p,
        stickers: stickers,
        media: stopVideo
            ? _media(
                mic: p.mediaState.micRequested,
                camera: false,
                share: p.mediaState.shareRequested,
              )
            : null,
      ),
    );
  }

  Future<InviteResult> invite(List<String> emails) async {
    final session = roomSession;
    final room = session?.room;
    if (session == null ||
        session.phase != RoomSessionPhase.joined ||
        room == null) {
      throw const ApiException('CONNECTION_CLOSED');
    }
    if (!session.isHost) throw const ApiException('HOST_REQUIRED');
    if (emails.isEmpty || RoomController.validateInviteEmails(emails) != null) {
      throw const ApiException('VALIDATION_ERROR');
    }
    return NotificationApi(signal: session.signal)
        .inviteMembers(roomId: room.roomId, emails: emails.join(', '));
  }

  void mute([Participant? target]) {
    if (isLiveRoom || !isHost) return;
    for (final p in others.toList()) {
      if (target == null || p == target) {
        _replace(
          p,
          media: _media(
            mic: false,
            camera: p.mediaState.cameraRequested,
            share: p.mediaState.shareRequested,
          ),
        );
      }
    }
    notifyListeners();
  }

  void admit(int userId, bool accept) {
    if (isLiveRoom || !isHost || locked && accept) return;
    final index = waiting.indexWhere((p) => p.userId == userId);
    if (index < 0) return;
    final guest = waiting.removeAt(index);
    // The preview simulates a subsequent PARTICIPANT_JOINED after approval.
    if (accept) {
      final participantId = 'p_guest_$userId';
      userIds[participantId] = guest.userId;
      members.add(
        Participant(
          participantId: participantId,
          displayName: guest.name,
          role: 'MEMBER',
          mediaState: _media(
            mic: guest.microphone && !muteOnEntry,
            camera: guest.camera,
          ),
        ),
      );
    }
    notifyListeners();
  }

  void transfer(Participant p) {
    if (isLiveRoom || !isHost || !others.contains(p)) return;
    _replace(self, role: 'MEMBER');
    _replace(p, role: 'HOST');
    waiting.clear();
    if (!can(Panel.share) && sharing) media(share: false);
    notifyListeners();
  }

  void remove(Participant p, {required bool block}) {
    if (isLiveRoom || !isHost || !others.contains(p)) return;
    members.remove(p);
    userIds.remove(p.participantId);
    photos.remove(p.participantId);
    if (block) blocked.add(p.participantId);
    if (focused == p.participantId) focused = null;
    notifyListeners();
  }

  void react(String value, {String? icon}) {
    if (interactions case final live?) {
      unawaited(live.react(value));
      return;
    }
    _reactionTimer?.cancel();
    update(() {
      reaction = value;
      stickerIcon = icon;
    });
    _reactionTimer = Timer(
      const Duration(seconds: 5),
      () => update(() {
        reaction = null;
        stickerIcon = null;
      }),
    );
  }

  @override
  void dispose() {
    game?.dispose();
    interactions?.dispose();
    roomSession?.removeListener(_onLiveChanged);
    liveMedia?.removeListener(_onLiveChanged);
    liveRecording?.removeListener(notifyListeners);
    _reactionTimer?.cancel();
    super.dispose();
  }
}
