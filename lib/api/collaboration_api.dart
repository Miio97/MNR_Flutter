import 'dart:async';

import 'signaling_client.dart';

class HandApi {
  HandApi(this.signal, this.roomId);
  final SignalGateway signal;
  final String roomId;
  StreamSubscription<SignalEvent> listen(void Function(Set<String>) receive) =>
      signal.onEvent('HAND_CHANGED', (event) {
        if (event.roomId != roomId) return;
        if (event.body['raised'] case List ids) {
          receive(ids.whereType<String>().toSet());
        }
      }, roomId: roomId);
  Future<Set<String>> sync() async {
    final r = await signal.request(
      'INTERACTION_SYNC',
      {'after': 0, 'includeBoard': false},
      roomId: roomId,
      expected: 'INTERACTION_REPLY',
    );
    return (r['hands'] as List).cast<String>().toSet();
  }

  Future<void> set(bool value) async {
    await signal.request(
      'HAND_SET',
      {'raised': value},
      roomId: roomId,
      expected: 'INTERACTION_REPLY',
    );
  }
}
