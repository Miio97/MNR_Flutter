import 'dart:async';

import 'signaling_client.dart';

/// Phản hồi lệnh và sự kiện đẩy dùng chung phiên WSS của cuộc họp.
final class CollaborationApi {
  const CollaborationApi(this.signal, this.roomId);
  final SignalGateway signal;
  final String roomId;

  Future<Map<String, dynamic>> draw(String type, Map<String, dynamic> body) =>
      _request(type, body);
  Future<Map<String, dynamic>> watchStage() =>
      _request('STAGE_WATCH', const {});
  Future<void> speech(double level) async {
    await _request('SPEECH_STATE', {'level': level});
  }

  Future<Map<String, dynamic>> _request(
    String type,
    Map<String, dynamic> body,
  ) =>
      signal.request(type, body, roomId: roomId, expected: 'INTERACTION_REPLY');

  Future<Object?> hands() async =>
      (await _request('INTERACTION_SYNC', {'includeBoard': false}))['hands'];
  Future<void> setHand(bool raised) async {
    await _request('HAND_SET', {'raised': raised});
  }

  Future<void> lower(String id) async {
    await _request('HAND_LOWER', {'targetParticipantId': id});
  }

  Future<void> send(String kind) async {
    await _request('REACTION_SEND', {'kind': kind});
  }

  StreamSubscription<SignalEvent> listen(
    String type,
    void Function(Map<String, dynamic>) receive,
  ) => signal.onEvent(type, (event) {
    if (event.roomId == roomId) receive(event.body);
  }, roomId: roomId);
}
