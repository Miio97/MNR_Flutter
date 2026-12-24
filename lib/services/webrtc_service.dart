import 'dart:async';

import '../api/media_api.dart';
import 'camera_service.dart';

/// PeerConnections and processed MediaStreamTrack live together in session.js.
final class WebRtcService {
  WebRtcService(this.camera, this.api);
  final CameraService camera;
  final MediaApi api;
  int _epoch = 0, _revision = -1;
  CameraMessage? _sources;
  bool active = false;
  bool sending = false;
  Future<void> join(String self, bool direct, bool cameraOn) async {
    final epoch = ++_epoch;
    final ice = await api.send('ICE_CONFIG');
    if (epoch != _epoch) return;
    final watch = await api.send('MEDIA_WATCH');
    if (epoch != _epoch) return;
    active = true;
    sending = cameraOn;
    await camera.send('join', {
      'self': self,
      'direct': direct,
      'iceServers': ice['iceServers'],
    });
    if (epoch == _epoch) sources(watch);
  }

  void sources(CameraMessage body) {
    final revision = body['revision'] as int? ?? 0;
    if (revision >= _revision && body['sources'] is Map) {
      _revision = revision;
      _sources = body['sources']['VIDEO'] as CameraMessage? ?? {};
    }
    if (active && _sources != null) unawaited(camera.send('sources', _sources));
  }

  Future<void> signal(CameraMessage message) async {
    final epoch = _epoch;
    final type = message['type'] as String;
    final id = message['id'];
    try {
      if (!active || (!sending && type == 'VIDEO_PUBLISH')) {
        throw StateError('inactive');
      }
      final body = await api.send(type, message['body'] as CameraMessage);
      if (epoch == _epoch) {
        await camera.send('reply', {'id': id, 'ok': true, 'body': body});
      }
    } catch (_) {
      if (epoch == _epoch) await camera.send('reply', {'id': id, 'ok': false});
    }
  }

  void reset() {
    _epoch++;
    active = sending = false;
    _revision = -1;
    _sources = null;
    unawaited(camera.send('reset'));
  }
}
