/// Tách yêu cầu bật thiết bị khỏi trạng thái phát do server xác nhận.
final class MediaState {
  final bool micRequested;
  final bool cameraRequested;
  final bool shareRequested;
  final bool audioPublishing;
  final bool videoPublishing;
  final bool sharePublishing;

  const MediaState({
    required this.micRequested,
    required this.cameraRequested,
    required this.shareRequested,
    required this.audioPublishing,
    required this.videoPublishing,
    required this.sharePublishing,
  });

  factory MediaState.fromJson(Map<String, dynamic> json) => MediaState(
    micRequested: json['micRequested'] as bool,
    cameraRequested: json['cameraRequested'] as bool,
    shareRequested: json['shareRequested'] as bool,
    audioPublishing: json['audioPublishing'] as bool,
    videoPublishing: json['videoPublishing'] as bool,
    sharePublishing: json['sharePublishing'] as bool,
  );

  Map<String, dynamic> toJson() => {
    'micRequested': micRequested,
    'cameraRequested': cameraRequested,
    'shareRequested': shareRequested,
    'audioPublishing': audioPublishing,
    'videoPublishing': videoPublishing,
    'sharePublishing': sharePublishing,
  };
}

/// Thành viên trong một phiên WebRTC (common.meeting.ParticipantView).
final class Participant {
  final String participantId;
  final String displayName;
  final String role;
  final MediaState mediaState;
  final bool stickersAllowed;

  const Participant({
    required this.participantId,
    required this.displayName,
    required this.role,
    required this.mediaState,
    this.stickersAllowed = false,
  });

  bool get isHost => role == 'HOST';
  bool get canUseStickers => isHost || stickersAllowed;

  factory Participant.fromJson(Map<String, dynamic> json) => Participant(
    participantId: json['participantId'] as String,
    displayName: json['displayName'] as String,
    role: json['role'] as String,
    mediaState: MediaState.fromJson(json['mediaState'] as Map<String, dynamic>),
    stickersAllowed: json['stickersAllowed'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'participantId': participantId,
    'displayName': displayName,
    'role': role,
    'mediaState': mediaState.toJson(),
    'stickersAllowed': stickersAllowed,
  };
}

/// Danh tính trong collaborationRoom và ảnh xem trước ở sảnh (có thể thiếu role).
final class RoomParticipant {
  final int userId;
  final String displayName;
  final String? role;

  const RoomParticipant({
    required this.userId,
    required this.displayName,
    this.role,
  });

  factory RoomParticipant.fromJson(Map<String, dynamic> json) =>
      RoomParticipant(
        userId: json['userId'] as int,
        displayName: json['displayName'] as String,
        role: json['role'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'displayName': displayName,
    'role': ?role,
  };
}

/// Một mục trong members/waiting của common.meeting.RoomResponse.
final class AdmissionMember {
  final int userId;
  final String name;
  final bool host;
  final bool microphone;
  final bool camera;

  AdmissionMember.fromJson(Map<String, dynamic> json)
    : userId = json['userId'] as int,
      name = json['name'] as String,
      host = json['host'] as bool,
      microphone = json['microphone'] as bool,
      camera = json['camera'] as bool;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'name': name,
    'host': host,
    'microphone': microphone,
    'camera': camera,
  };
}
