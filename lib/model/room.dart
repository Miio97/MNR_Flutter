import 'participant.dart';

/// Giữ nguyên mã server trong roomType. Dùng kiểu này để chọn bố cục.
enum RoomType {
  meeting,
  personal,
  social,
  classroom,
  webinar,
  unknown;

  static RoomType fromCode(String? code) => switch (code) {
    'PERSONAL' => personal,
    'SOCIAL' || 'ENTERTAINMENT' => social,
    'CLASSROOM' || 'EDUCATION' => classroom,
    'WEBINAR' || 'PRESENTATION' => webinar,
    null ||
    'MEETING' ||
    'TEAM' ||
    'DEVELOPMENT' ||
    'IDEA' ||
    'INTERVIEW' ||
    'SCHEDULE' => meeting,
    _ => unknown,
  };
}

List<T> _items<T>(Object? values, T Function(Map<String, dynamic>) parse) =>
    List.unmodifiable((values as List).cast<Map<String, dynamic>>().map(parse));

/// POST /api/v1/rooms. Chỉ dùng trong yêu cầu, không lưu PIN trong model phòng.
final class CreateRoomRequest {
  final String name;
  final String pin;
  final String roomType;
  final int? capacity;
  final bool locked;

  const CreateRoomRequest({
    required this.name,
    required this.pin,
    this.roomType = 'MEETING',
    this.capacity,
    this.locked = false,
  });

  Map<String, dynamic> toJson() => {
    'action': 'CREATE_ROOM',
    'name': name,
    'pin': pin,
    'roomType': roomType,
    'capacity': ?capacity,
    'locked': locked,
  };
}

/// Dữ liệu preview sau LOOKUP_ROOM. roomId là mã phiên dùng cho signaling.
final class RoomPreview {
  final String roomId;
  final String joinCode;
  final String name;
  final String status;
  final bool locked;
  final int capacity;
  final int participantCount;
  final String roomType;

  RoomPreview.fromJson(Map<String, dynamic> json)
    : roomId = json['roomId'] as String,
      joinCode = json['joinCode'] as String,
      name = json['name'] as String,
      status = json['status'] as String,
      locked = json['locked'] as bool,
      capacity = json['capacity'] as int,
      participantCount = json['participantCount'] as int,
      roomType = json['roomType'] as String? ?? 'MEETING';

  Map<String, dynamic> toJson() => {
    'roomId': roomId,
    'joinCode': joinCode,
    'name': name,
    'status': status,
    'locked': locked,
    'capacity': capacity,
    'participantCount': participantCount,
    'roomType': roomType,
  };
}

/// common.room.RoomInfo trong danh sách phòng và collaborationRoom.
/// people là số người đang tham gia. Danh sách xem trước có thể ngắn hơn.
final class RoomInfo {
  final int id;
  final String code;
  final String name;
  final int hostId;
  final DateTime createdAt;
  final String status;
  final bool locked;
  final int capacity;
  final int people;
  final List<RoomParticipant> participants;
  final String? roomType;
  final DateTime? recentAt;
  final int? participantCount;

  RoomInfo.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      code = json['code'] as String,
      name = json['name'] as String,
      hostId = json['hostId'] as int,
      createdAt = DateTime.parse(json['createdAt'] as String).toUtc(),
      status = json['status'] as String,
      locked = json['locked'] as bool,
      capacity = json['capacity'] as int,
      people = json['people'] as int,
      participants = _items(
        json['participants'] ?? const [],
        RoomParticipant.fromJson,
      ),
      roomType = json['roomType'] as String?,
      recentAt = json['recentAt'] == null
          ? null
          : DateTime.parse(json['recentAt'] as String).toUtc(),
      participantCount = json['participantCount'] as int?;

  bool get isClosed => status == 'DA_DONG' || status == 'CLOSED';

  Map<String, dynamic> toJson() => {
    'id': id,
    'code': code,
    'name': name,
    'hostId': hostId,
    'createdAt': createdAt.toIso8601String(),
    'status': status,
    'locked': locked,
    'capacity': capacity,
    'people': people,
    'participants': participants.map((p) => p.toJson()).toList(),
    'roomType': ?roomType,
    'recentAt': ?recentAt?.toIso8601String(),
    'participantCount': ?participantCount,
  };
}

/// ROOM_CATALOG_SNAPSHOT và ROOM_CATALOG_CHANGED có cùng cấu trúc.
/// evicted là phòng ra khỏi trang hiện tại, removed là phòng không còn được xem.
final class RoomCatalog {
  final String watchId;
  final bool snapshot;
  final int revision;
  final List<RoomInfo> rooms;
  final List<int> removed;
  final List<int> evicted;
  final List<int> cleaning;

  RoomCatalog.fromJson(Map<String, dynamic> json)
    : watchId = json['watchId'] as String,
      snapshot = json['snapshot'] as bool,
      revision = json['revision'] as int,
      rooms = _items(json['rooms'], RoomInfo.fromJson),
      removed = List<int>.unmodifiable(json['removed'] as List),
      evicted = List<int>.unmodifiable(json['evicted'] as List),
      cleaning = List<int>.unmodifiable(json['cleaning'] as List);

  Map<String, dynamic> toJson() => {
    'watchId': watchId,
    'snapshot': snapshot,
    'revision': revision,
    'rooms': rooms.map((room) => room.toJson()).toList(),
    'removed': removed,
    'evicted': evicted,
    'cleaning': cleaning,
  };
}

/// common.meeting.RoomSnapshot. Phòng mới tạo có thể chưa có host đang kết nối.
final class Room {
  final String roomId;
  final String joinCode;
  final String name;
  final String status;
  final bool locked;
  final int capacity;
  final String? hostParticipantId;
  final int revision;
  final List<Participant> participants;
  final RoomInfo? collaborationRoom;
  final String roomType;

  Room.fromJson(Map<String, dynamic> json)
    : roomId = json['roomId'] as String,
      joinCode = json['joinCode'] as String,
      name = json['name'] as String,
      status = json['status'] as String,
      locked = json['locked'] as bool,
      capacity = json['capacity'] as int,
      hostParticipantId = json['hostParticipantId'] as String?,
      revision = json['revision'] as int,
      participants = _items(json['participants'], Participant.fromJson),
      collaborationRoom = json['collaborationRoom'] == null
          ? null
          : RoomInfo.fromJson(
              json['collaborationRoom'] as Map<String, dynamic>,
            ),
      roomType = json['roomType'] as String? ?? 'MEETING';

  int? get databaseRoomId => collaborationRoom?.id;
  bool get isClosed => status == 'CLOSED';

  Map<String, dynamic> toJson() => {
    'roomId': roomId,
    'joinCode': joinCode,
    'name': name,
    'status': status,
    'locked': locked,
    'capacity': capacity,
    'hostParticipantId': ?hostParticipantId,
    'revision': revision,
    'participants': participants.map((p) => p.toJson()).toList(),
    'collaborationRoom': ?collaborationRoom?.toJson(),
    'roomType': roomType,
  };
}

/// Giá trị body.join của JOIN_ROOM, ADMISSION_STATUS và RESUME_ROOM.
final class RoomJoinReply {
  final String selfParticipantId;
  final Room room;

  RoomJoinReply.fromJson(Map<String, dynamic> json)
    : selfParticipantId = json['selfParticipantId'] as String,
      room = Room.fromJson(json['room'] as Map<String, dynamic>);

  bool get isHost => selfParticipantId == room.hostParticipantId;

  Map<String, dynamic> toJson() => {
    'selfParticipantId': selfParticipantId,
    'room': room.toJson(),
  };
}

/// Một thay đổi trong phòng. null nghĩa là giữ nguyên, kể cả với locked.
final class RoomDelta {
  final int revision;
  final Participant? member;
  final int? userId;
  final String? removed;
  final String? host;
  final bool? locked;

  RoomDelta.fromJson(Map<String, dynamic> json)
    : revision = json['revision'] as int,
      member = json['member'] == null
          ? null
          : Participant.fromJson(json['member'] as Map<String, dynamic>),
      userId = json['userId'] as int?,
      removed = json['removed'] as String?,
      host = json['host'] as String?,
      locked = json['locked'] as bool? {
    if (member != null && userId == null) {
      throw const FormatException('Missing userId for room member');
    }
  }

  bool follows(Room previous) => revision == previous.revision + 1;

  /// Hai danh sách dùng cùng thứ tự. Nếu không xác định được đúng danh tính
  /// thì yêu cầu lại GET_ROOM thay vì gắn userId cho nhầm thành viên.
  Room? applyTo(Room previous) {
    if (!follows(previous)) return null;
    final info = previous.collaborationRoom;
    final people = previous.participants.map((p) => p.toJson()).toList();
    final identities = info?.participants.map((p) => p.toJson()).toList();
    if (identities != null && identities.length != people.length) return null;

    if (removed != null) {
      final index = people.indexWhere((p) => p['participantId'] == removed);
      if (index < 0) return null;
      people.removeAt(index);
      identities?.removeAt(index);
    }
    final changed = member;
    if (changed != null) {
      final index = people.indexWhere(
        (p) => p['participantId'] == changed.participantId,
      );
      final identity = RoomParticipant(
        userId: userId!,
        displayName: changed.displayName,
        role: changed.isHost ? 'CHU_PHONG' : 'THANH_VIEN',
      ).toJson();
      if (index < 0) {
        if (identities?.any((p) => p['userId'] == userId) ?? false) return null;
        people.add(changed.toJson());
        identities?.add(identity);
      } else {
        if (identities != null && identities[index]['userId'] != userId) {
          return null;
        }
        people[index] = changed.toJson();
        identities?[index] = identity;
      }
    }

    var hostId = info?.hostId;
    if (host != null) {
      final hostIndex = people.indexWhere((p) => p['participantId'] == host);
      if (hostIndex < 0) return null;
      hostId = identities?[hostIndex]['userId'] as int?;
      for (var i = 0; i < people.length; i++) {
        people[i]['role'] = i == hostIndex ? 'HOST' : 'MEMBER';
        if (identities != null) {
          identities[i]['role'] = i == hostIndex ? 'CHU_PHONG' : 'THANH_VIEN';
        }
      }
    }
    return Room.fromJson({
      ...previous.toJson(),
      'revision': revision,
      'hostParticipantId': host ?? previous.hostParticipantId,
      'locked': locked ?? previous.locked,
      'participants': people,
      if (info != null)
        'collaborationRoom': {
          ...info.toJson(),
          'hostId': hostId,
          'locked': locked ?? previous.locked,
          'people': people.length,
          if (info.participantCount != null) 'participantCount': people.length,
          'participants': identities,
        },
    });
  }

  Map<String, dynamic> toJson() => {
    'revision': revision,
    'member': ?member?.toJson(),
    'userId': ?userId,
    'removed': ?removed,
    'host': ?host,
    'locked': ?locked,
  };
}

/// Quyền và danh sách chờ của host dùng version riêng với revision của phòng.
final class AdmissionState {
  final String roomId;
  final int version;
  final RoomResponse state;

  AdmissionState.fromJson(Map<String, dynamic> json)
    : roomId = json['roomId'] as String,
      version = json['version'] as int,
      state = RoomResponse.fromJson(json['state'] as Map<String, dynamic>);
}

/// Kết quả /room-control hoặc admission.state. ticket chỉ dùng trong phiên.
final class RoomResponse {
  final bool success;
  final String code;
  final String message;
  final RoomView? room;
  final String? ticket;
  final List<AdmissionMember> members;
  final List<AdmissionMember> waiting;
  final bool pending;

  RoomResponse.fromJson(Map<String, dynamic> json)
    : success = json['success'] as bool,
      code = json['code'] as String,
      message = json['message'] as String? ?? '',
      room = json['room'] == null
          ? null
          : RoomView.fromJson(json['room'] as Map<String, dynamic>),
      ticket = json['ticket'] as String?,
      members = _items(json['members'] ?? const [], AdmissionMember.fromJson),
      waiting = _items(json['waiting'] ?? const [], AdmissionMember.fromJson),
      pending = json['pending'] as bool? ?? false;
}

final class RoomView {
  final int id;
  final String name;
  final String code;
  final int capacity;
  final bool locked;
  final bool approval;
  final bool closed;

  RoomView.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      name = json['name'] as String,
      code = json['code'] as String,
      capacity = json['capacity'] as int,
      locked = json['locked'] as bool,
      approval = json['approval'] as bool,
      closed = json['closed'] as bool;
}
