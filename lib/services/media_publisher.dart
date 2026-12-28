import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../api/media_api.dart';
import 'screen_playback.dart';

/// The signaling server expects a single complete description, no trickle ICE.
/// Trên điện thoại thật có nhiều giao diện mạng (4G/Wi-Fi/IPv6), WebRTC có thể
/// giữ trạng thái Gathering >12s dù đã thu thập xong các candidate khả dụng.
/// Chốt SDP ngay khi Complete hoặc sau cửa sổ ổn định candidate / tối đa 4 giây.
Future<String> completeSdp(RTCPeerConnection pc, {bool answer = false}) async {
  final gathered = Completer<void>();
  Timer? settleTimer;
  final previous = pc.onIceGatheringState;
  Function(RTCIceCandidate)? previousCandidate;
  var hookedCandidate = false;

  pc.onIceGatheringState = (state) {
    previous?.call(state);
    if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
        !gathered.isCompleted) {
      gathered.complete();
    }
  };

  try {
    previousCandidate = pc.onIceCandidate;
    pc.onIceCandidate = (candidate) {
      previousCandidate?.call(candidate);
      final raw = candidate.candidate;
      if (raw == null || raw.isEmpty) {
        if (!gathered.isCompleted) gathered.complete();
        return;
      }
      settleTimer?.cancel();
      settleTimer = Timer(const Duration(milliseconds: 1100), () {
        if (!gathered.isCompleted) gathered.complete();
      });
    };
    hookedCandidate = true;
  } on Object {
    // Các đối tượng Fake trong bài kiểm thử đơn vị có thể không cài đặt onIceCandidate.
  }

  try {
    final desc = answer ? await pc.createAnswer() : await pc.createOffer();
    await pc.setLocalDescription(desc);
    if (pc.iceGatheringState !=
        RTCIceGatheringState.RTCIceGatheringStateComplete) {
      await gathered.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () {},
      );
    }
    final sdp = (await pc.getLocalDescription())?.sdp ?? desc.sdp;
    if (sdp == null || sdp.isEmpty || sdp.length > 110000) {
      throw StateError('Invalid local SDP');
    }
    return sdp;
  } finally {
    settleTimer?.cancel();
    pc.onIceGatheringState = previous;
    if (hookedCandidate) {
      try {
        pc.onIceCandidate = previousCandidate;
      } on Object {
        // Fake trong kiểm thử có thể không hỗ trợ gán lại onIceCandidate.
      }
    }
  }
}

Future<void> closePeer(RTCPeerConnection pc) async {
  try {
    await pc.close();
  } catch (_) {}
  try {
    await pc.dispose();
  } catch (_) {}
}

typedef PeerFactory = Future<RTCPeerConnection> Function(
  Map<String, dynamic> config,
);

final class _Sender {
  _Sender(this.stream);
  final MediaStream stream;
  RTCPeerConnection? pc;
  ScreenPlayback? playback;
  String? id;
  bool answered = false;
  Timer? monitor;
  late Future<bool> ready;
}

/// One publication per kind. A late answer cannot reactivate a stopped track.
class MediaPublisher {
  MediaPublisher(
    this.api,
    this.failure, {
    this.createPeer = createPeerConnection,
  });
  final MediaApi api;
  final void Function(String) failure;
  final PeerFactory createPeer;
  final _senders = <String, _Sender>{};
  final _early = <String, String>{};
  String? publication(String kind) => _senders[kind]?.id;
  bool isPublishing(String kind) => _senders.containsKey(kind);
  RTCPeerConnection? activePeer(String kind) {
    final sender = _senders[kind];
    return sender?.answered == true ? sender?.pc : null;
  }

  Future<bool> publish(
    String kind,
    MediaStream stream,
    List<dynamic> ice, {
    required bool direct,
    bool relay = false,
    String? screenPublication,
  }) {
    final old = _senders[kind];
    if (old != null && old.stream == stream) return old.ready;
    stop(kind);
    final sender = _senders[kind] = _Sender(stream);
    return sender.ready = _start(
      sender,
      kind,
      ice,
      direct,
      relay,
      screenPublication: screenPublication,
    );
  }

  Future<bool> _start(
    _Sender sender,
    String kind,
    List<dynamic> ice,
    bool direct,
    bool relay, {
    String? screenPublication,
  }) async {
    bool current() => _senders[kind] == sender;
    try {
      final String offer;
      if (kind == 'SCREEN_AUDIO' && sender.stream.getAudioTracks().isEmpty) {
        final videoId = sender.stream.getVideoTracks().first.id!;
        final playback = sender.playback = ScreenPlayback.forVideo(videoId);
        if (playback == null ||
            screenPublication == null ||
            screenPublication.isEmpty) {
          throw StateError('Missing screen publication');
        }
        offer = await playback.offer(ice, relay, () {
          if (!current()) return;
          if (direct) unawaited(_notice('DIRECT_FAILED'));
          stop(kind);
          failure(kind);
        });
      } else {
        final pc = await createPeer({
          'iceServers': ice,
          'sdpSemantics': 'unified-plan',
          if (relay) 'iceTransportPolicy': 'relay',
        });
        if (!current()) {
          await closePeer(pc);
          return false;
        }
        sender.pc = pc;
        if (direct) {
          pc.onSelectedCandidatePairChanged = (pair) {
            if (current() &&
                [
                  pair.local,
                  pair.remote,
                ].any((c) => c.candidate?.contains(' typ relay') == true)) {
              unawaited(_notice('DIRECT_TURN'));
            }
          };
        }
        pc.onConnectionState = (state) {
          if (current() &&
              state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
            if (direct) unawaited(_notice('DIRECT_FAILED'));
            stop(kind);
            failure(kind);
          }
        };
        final isAudioKind = kind == 'AUDIO' || kind == 'SCREEN_AUDIO';
        final tracks = isAudioKind
            ? sender.stream.getAudioTracks()
            : sender.stream.getVideoTracks();
        if (tracks.isEmpty) {
          throw StateError('Missing $kind track');
        }
        final track = tracks.first;
        await pc.addTransceiver(
          track: track,
          init: RTCRtpTransceiverInit(
            direction: TransceiverDirection.SendOnly,
            streams: [sender.stream],
          ),
        );
        if (!current()) return false;
        offer = await completeSdp(pc);
      }
      if (!current()) return false;
      final reply = await api.send('${kind}_PUBLISH', {
        'sdp': offer,
        if (direct) 'direct': true,
        if (kind == 'SCREEN_AUDIO' &&
            screenPublication != null &&
            screenPublication.isNotEmpty)
          'publication': screenPublication,
      });
      if (!current()) return false;
      final id = sender.id = reply['transport'] as String;
      if (kind == 'SCREEN') {
        final videoId = sender.stream.getVideoTracks().first.id;
        if (videoId == null ||
            ScreenPlayback.forVideo(videoId)?.observing != true) {
          _watchProjection(sender, sender.pc!);
        }
      }
      final answer = direct ? _early.remove(id) : reply['sdp'] as String?;
      if (answer != null) {
        await _answer(sender, answer);
      } else if (!direct) {
        throw StateError('Missing SFU answer');
      }
      return current();
    } catch (_) {
      if (current()) {
        stop(kind);
        failure(kind);
      }
      return false;
    }
  }

  Future<void> _answer(_Sender sender, String answer) async {
    if (sender.answered) return;
    sender.answered = true;
    if (sender.playback case final playback?) {
      return playback.answer(answer);
    }
    await sender.pc!.setRemoteDescription(
      RTCSessionDescription(answer, 'answer'),
    );
  }

  Future<void> directAnswer(Map<String, dynamic> body) async {
    final id = body['publication'], sdp = body['sdp'];
    if (id is! String || sdp is! String || sdp.isEmpty || sdp.length > 110000) {
      return;
    }
    for (final entry in _senders.entries) {
      final sender = entry.value;
      if (sender.id != id) continue;
      try {
        await _answer(sender, sdp);
      } catch (_) {
        if (_senders[entry.key] == sender) {
          stop(entry.key);
          failure(entry.key);
        }
      }
      return;
    }
    if (_senders.values.any((s) => s.id == null)) {
      if (_early.length >= 4) _early.remove(_early.keys.first);
      _early[id] = sdp;
    }
  }

  Future<void> _notice(String type) async {
    try {
      await api.send(type);
    } catch (_) {}
  }

  // Some Android builds revoke MediaProjection without firing track.onEnded.
  // Detect a source that stops delivering frames while the peer is connected.
  void _watchProjection(_Sender sender, RTCPeerConnection pc) {
    num? previous;
    int stalled = 0;
    bool polling = false;
    sender.monitor = Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (polling ||
          pc.connectionState !=
              RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        return;
      }
      polling = true;
      try {
        final reports = await pc.getStats();
        if (_senders['SCREEN'] != sender) return;
        final count = reports
            .where((r) => r.type == 'media-source')
            .map((r) => r.values['frames'])
            .whereType<num>()
            .firstOrNull;
        if (count == null) return;
        stalled = previous == count ? stalled + 1 : 0;
        previous = count;
        if (stalled >= 4) {
          stop('SCREEN');
          failure('SCREEN');
        }
      } catch (_) {
        // Stats are unavailable on some WebRTC builds.
      } finally {
        polling = false;
      }
    });
  }

  void stop(String kind) {
    final sender = _senders.remove(kind);
    sender?.monitor?.cancel();
    unawaited(sender?.playback?.closePeer());
    if (sender?.pc case final pc?) unawaited(closePeer(pc));
  }

  void close() {
    for (final key in _senders.keys.toList()) {
      stop(key);
    }
    _early.clear();
  }
}
