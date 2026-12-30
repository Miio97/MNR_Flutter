import 'dart:async';

import '../model/recording_state.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// WSS chỉ trao đổi quyền và trạng thái. Dữ liệu MP4 nằm trên thiết bị.
final class RecordingApi {
  const RecordingApi(this._signal, this.roomId);

  final SignalGateway _signal;
  final String roomId;

  Future<RecordingState> _send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) async {
    final reply = await _signal.request(
      type,
      body,
      roomId: roomId,
      expected: 'RECORDING_REPLY',
    );
    try {
      return RecordingState.fromJson(reply);
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  Future<RecordingState> sync() => _send('RECORDING_SYNC');
  Future<RecordingState> setCatchUp(bool allowed) =>
      _send('RECORDING_CATCHUP', {'allowed': allowed});
  Future<RecordingState> requestPermission() => _send('RECORDING_REQUEST');
  Future<RecordingState> setPermission(String participantId, bool allowed) =>
      _send('RECORDING_PERMISSION', {
        'targetParticipantId': participantId,
        'allowed': allowed,
      });
  Future<RecordingState> start() => _send('RECORDING_START');
  Future<RecordingState> pause() => _send('RECORDING_PAUSE');
  Future<RecordingState> resume() => _send('RECORDING_RESUME');
  Future<RecordingState> stop() => _send('RECORDING_STOP');

  StreamSubscription<SignalEvent> onChanged(
    void Function(RecordingState) receive,
    void Function() invalid,
  ) => _signal.onEvent('RECORDING_CHANGED', (event) {
    if (event.roomId != roomId) return;
    try {
      receive(RecordingState.fromJson(event.body));
    } on FormatException {
      invalid();
    }
  }, roomId: roomId);
}
