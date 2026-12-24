import '../model/room.dart';
import '../services/session_service.dart';
import 'api_exception.dart';

class MeetingApi {
  MeetingApi(this.session);
  final SessionService session;
  Future<RoomPreview> lookup(String code, String pin) async {
    final result = await session.api.post(
      'rooms',
      data: {'action': 'LOOKUP_ROOM', 'joinCode': code, 'pin': pin},
    );
    return RoomPreview.fromJson(result['preview'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> request(
    String roomId,
    String type,
    Map<String, dynamic> body,
    String expected,
  ) => session.signal.request(type, body, roomId: roomId, expected: expected);
  Future<RoomJoinReply> enter(
    RoomPreview room,
    String pin,
    bool camera, {
    String? resume,
    bool status = false,
  }) async {
    final reply = await request(
      room.roomId,
      resume != null
          ? 'RESUME_ROOM'
          : status
          ? 'ADMISSION_STATUS'
          : 'JOIN_ROOM',
      resume != null
          ? {'participantId': resume}
          : status
          ? {}
          : {
              'joinCode': room.joinCode,
              'pin': pin,
              'mic': false,
              'camera': camera,
            },
      resume != null ? 'ROOM_RESUMED' : 'ROOM_JOINED',
    );
    final joined = RoomJoinReply.fromJson(
      reply['join'] as Map<String, dynamic>,
    );
    if (joined.room.roomId != room.roomId ||
        (resume != null && joined.selfParticipantId != resume)) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return joined;
  }
}
