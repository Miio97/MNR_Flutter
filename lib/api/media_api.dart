import '../config.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// The renderer may negotiate only video for the room selected by Flutter.
class MediaApi {
  MediaApi(this.signal, this.roomId);
  final SignalingClient signal;
  final String roomId;
  Future<Map<String, dynamic>> send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) async {
    final expected = switch (type) {
      'VIDEO_PUBLISH' ||
      'VIDEO_SUBSCRIBE' ||
      'VIDEO_UNSUBSCRIBE' ||
      'VIDEO_STOP' => 'VIDEO_REPLY',
      'DIRECT_ANSWER' => 'DIRECT_REPLY',
      'MEDIA_WATCH' => 'MEDIA_REPLY',
      'ICE_CONFIG' => 'ICE_REPLY',
      _ => throw const ApiException('INVALID_REQUEST'),
    };
    final id = newId();
    final result = await signal.request(
      type,
      body,
      roomId: roomId,
      expected: expected,
      id: id,
    );
    if (type == 'VIDEO_SUBSCRIBE' || type == 'VIDEO_PUBLISH') {
      return {'transport': id, ...result};
    }
    return result;
  }
}
