import '../config.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Trao đổi cấu hình ICE và các bản tin đàm phán WebRTC qua WSS.
class MediaApi {
  MediaApi(this.signal, this.roomId);
  final SignalGateway signal;
  final String roomId;

  Future<Map<String, dynamic>> send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) async {
    final expected = switch (type) {
      'VIDEO_PUBLISH' ||
      'VIDEO_SUBSCRIBE' ||
      'VIDEO_UNSUBSCRIBE' ||
      'VIDEO_STOP' ||
      'VIDEO_LAYER' ||
      'VIDEO_PAUSE' ||
      'VIDEO_RESUME' ||
      'VIDEO_STATE' => 'VIDEO_REPLY',
      'AUDIO_PUBLISH' ||
      'AUDIO_SUBSCRIBE' ||
      'AUDIO_UNSUBSCRIBE' ||
      'AUDIO_STOP' ||
      'AUDIO_PAUSE' ||
      'AUDIO_RESUME' ||
      'AUDIO_STATE' => 'AUDIO_REPLY',
      'SCREEN_AUDIO_PUBLISH' ||
      'SCREEN_AUDIO_SUBSCRIBE' ||
      'SCREEN_AUDIO_UNSUBSCRIBE' ||
      'SCREEN_AUDIO_STOP' ||
      'SCREEN_AUDIO_STATE' => 'SCREEN_AUDIO_REPLY',
      'SCREEN_PUBLISH' ||
      'SCREEN_SUBSCRIBE' ||
      'SCREEN_UNSUBSCRIBE' ||
      'SCREEN_STOP' ||
      'SCREEN_LAYER' ||
      'SCREEN_STATE' => 'SCREEN_REPLY',
      'DIRECT_ANSWER' || 'DIRECT_TURN' || 'DIRECT_FAILED' => 'DIRECT_REPLY',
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
    if (type.endsWith('_SUBSCRIBE') || type.endsWith('_PUBLISH')) {
      final transport = (result['transport'] as String?) ?? id;
      return {...result, 'transport': transport};
    }
    return result;
  }
}
