import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
// flutter_webrtc 1.8.0 exposes the peer ID only on its native track class.
// ignore: implementation_imports
import 'package:flutter_webrtc/src/native/media_stream_track_impl.dart'
    show MediaStreamTrackNative;

import 'dart:io';

import 'media_publisher.dart';
import 'adaptive_video_service.dart';

import '../api/media_api.dart';
import 'camera_service.dart';

typedef ReceivedTrack = ({
  String participantId,
  String kind,
  String id,
  String peer,
});

/// Một kết nối nhận video từ xa (`recvonly`) của một thành viên khác qua `flutter_webrtc`.
abstract interface class RemoteVideoReceiver {
  RTCVideoRenderer? get renderer;
  bool get hasVideoTrack;

  /// Tạo SDP offer nhận (`recvonly`) cho phòng SFU sau khi gom đủ ICE.
  Future<String> createSfuOffer();

  /// Áp SDP answer từ SFU cho kết nối nhận.
  Future<void> applySfuAnswer(String sdp);

  /// Phòng `PERSONAL`: nhận SDP offer trực tiếp, áp remote, tạo answer kèm đủ ICE.
  Future<String> acceptDirectOfferAndCreateAnswer(String offerSdp);

  Future<void> dispose();
}

/// Cổng tạo phiên nhận video từ xa qua `flutter_webrtc` (giả lập sạch trong kiểm thử).
abstract interface class RemoteVideoGateway {
  Future<RemoteVideoReceiver> createReceiver({
    required List<dynamic> iceServers,
    required VoidCallback onTrackReady,
  });
}

final class _FlutterWebRtcReceiver implements RemoteVideoReceiver {
  _FlutterWebRtcReceiver({
    required this.pc,
    this.renderer,
    required this.audio,
  });

  final bool audio;
  final RTCPeerConnection pc;
  MediaStreamTrackNative? source;
  @override
  final RTCVideoRenderer? renderer;
  final List<MediaStream> _retainedStreams = [];
  MediaStreamTrack? _retainedAudioTrack;
  bool _hasTrack = false;
  bool _disposed = false;

  @override
  bool get hasVideoTrack => _hasTrack && !_disposed;

  void markTrack(MediaStream stream) {
    if (_disposed) return;
    _retainedStreams
      ..clear()
      ..add(stream);
    renderer?.srcObject = stream;
    _hasTrack = true;
  }

  void markAudioTrack(MediaStreamTrack track, List<MediaStream> streams) {
    if (_disposed) return;
    _retainedAudioTrack = track;
    _retainedStreams
      ..clear()
      ..addAll(streams);
    track.enabled = true;
    _hasTrack = true;
  }

  @override
  Future<String> createSfuOffer() async {
    await pc.addTransceiver(
      kind: audio
          ? RTCRtpMediaType.RTCRtpMediaTypeAudio
          : RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    return completeSdp(pc);
  }

  @override
  Future<void> applySfuAnswer(String sdp) async {
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
  }

  @override
  Future<String> acceptDirectOfferAndCreateAnswer(String offerSdp) async {
    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    return completeSdp(pc, answer: true);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    source = null;
    _hasTrack = false;
    _retainedAudioTrack?.enabled = false;
    _retainedAudioTrack = null;
    _retainedStreams.clear();
    try {
      await pc.close();
    } catch (_) {}
    try {
      await pc.dispose();
    } catch (_) {}
    try {
      renderer?.srcObject = null;
      await renderer?.dispose();
    } catch (_) {}
  }
}

/// Phiên nhận giả lập tự động khi chạy trong môi trường `flutter test` không có plugin gốc.
final class _HeadlessTestReceiver implements RemoteVideoReceiver {
  _HeadlessTestReceiver(this._onTrackReady);
  final VoidCallback _onTrackReady;
  bool _hasTrack = false;

  @override
  RTCVideoRenderer? get renderer => null;

  @override
  bool get hasVideoTrack => _hasTrack;

  @override
  Future<String> createSfuOffer() async => 'v=0\r\ns=headless-offer\r\n';

  @override
  Future<void> applySfuAnswer(String sdp) async {
    _hasTrack = true;
    _onTrackReady();
  }

  @override
  Future<String> acceptDirectOfferAndCreateAnswer(String offerSdp) async {
    _hasTrack = true;
    _onTrackReady();
    return 'v=0\r\ns=headless-answer\r\n';
  }

  @override
  Future<void> dispose() async {
    _hasTrack = false;
  }
}

final class _DefaultRemoteVideoGateway implements RemoteVideoGateway {
  const _DefaultRemoteVideoGateway(this.audio, this.relay);
  final bool audio, relay;

  @override
  Future<RemoteVideoReceiver> createReceiver({
    required List<dynamic> iceServers,
    required VoidCallback onTrackReady,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return _HeadlessTestReceiver(onTrackReady);
    }
    final renderer = audio ? null : RTCVideoRenderer();
    try {
      await renderer?.initialize();
      final pc = await createPeerConnection({
        'iceServers': iceServers,
        if (relay) 'iceTransportPolicy': 'relay',
        'sdpSemantics': 'unified-plan',
      });
      final receiver = _FlutterWebRtcReceiver(
        pc: pc,
        renderer: renderer,
        audio: audio,
      );
      pc.onTrack = (RTCTrackEvent event) {
        if (event.track.kind != (audio ? 'audio' : 'video')) return;
        if (event.track case final MediaStreamTrackNative track) {
          receiver.source = track;
        }
        if (audio) {
          receiver.markAudioTrack(event.track, event.streams);
          onTrackReady();
          return;
        }
        final stream = event.streams.isNotEmpty ? event.streams.first : null;
        if (stream != null) {
          receiver.markTrack(stream);
          onTrackReady();
        } else {
          createLocalMediaStream('rx_${event.track.id ?? "video"}').then((s) {
            s.addTrack(event.track);
            receiver.markTrack(s);
            onTrackReady();
          });
        }
      };
      return receiver;
    } catch (_) {
      await renderer?.dispose();
      rethrow;
    }
  }
}

final class _ActiveSubscription {
  _ActiveSubscription({
    required this.participantId,
    required this.publication,
    required this.layer,
  });

  final String participantId;
  final String publication;
  String layer;
  String? transport;
  RemoteVideoReceiver? receiver;
  bool negotiating = true;
  bool closed = false;
}

/// One room session. Only camera video follows the viewport. Audio and
/// presentation streams stay subscribed across page and layout changes.
final class WebRtcService {
  WebRtcService(
    this.api, {
    this.remoteGateway,
    this.fetchHttpIce,
    this.onChanged,
    this.onReceiveError,
    required this.onPublishError,
    PeerFactory? createPeer,
  }) {
    publisher = MediaPublisher(
      api,
      onPublishError,
      createPeer: createPeer ?? createPeerConnection,
    );
  }
  final MediaApi api;
  final RemoteVideoGateway? remoteGateway;
  final Future<Map<String, dynamic>> Function()? fetchHttpIce;
  final VoidCallback? onChanged;
  final void Function(String)? onReceiveError;
  final void Function(String) onPublishError;
  late final MediaPublisher publisher;
  final _channels = <String, _Channel>{};
  int _epoch = 0, _revision = -1;
  bool active = false, _direct = false, relay = false;
  List<dynamic> _iceServers = [];
  Timer? _refresh;
  CameraMessage? _snapshot;
  Set<String>? _visible;
  String? _priority;
  _Channel? get _video => _channels['VIDEO'];
  RTCVideoRenderer? rendererFor(String participantId) =>
      _video?.rendererFor(participantId);
  RTCVideoRenderer? get screen => _channels['SCREEN']?.firstRenderer;
  String? get remoteScreenPublication => _channels['SCREEN']
      ?._subscriptions
      .values
      .where(
        (sub) =>
            !sub.closed &&
            sub.participantId == screenSharerParticipantId &&
            identical(sub.receiver?.renderer, screen),
      )
      .firstOrNull
      ?.publication;
  String? get screenSharerParticipantId =>
      _channels['SCREEN']?.firstParticipantId;
  bool get hasRemoteScreen => _channels['SCREEN']?.hasAnyActiveTrack ?? false;
  bool get hasRemoteScreenAudio =>
      _channels['SCREEN_AUDIO']?.hasAnyActiveTrack ?? false;
  String? publicationOf(String kind) => publisher.publication(kind);

  void limitIncomingVideo(bool limited) {
    final video = _video;
    if (video == null || !active || _direct || video.limited == limited) return;
    video.limited = limited;
    video._reconcileSubscriptions();
  }

  List<MediaPeer> get statsPeers => [
    if (active)
      for (final c in _channels.values) ...[
        if (publisher.activePeer(c.kind) case final pc?)
          (kind: c.kind, participant: c._self!, sending: true, pc: pc),
        for (final sub in c._subscriptions.values)
          if (!sub.closed &&
              !sub.negotiating &&
              sub.receiver is _FlutterWebRtcReceiver)
            (
              kind: c.kind,
              participant: sub.participantId,
              sending: false,
              pc: (sub.receiver as _FlutterWebRtcReceiver).pc,
            ),
      ],
  ];

  /// Only tracks already received by this room. No new subscriptions for capture.
  Iterable<ReceivedTrack> get receivedTracks sync* {
    for (final channel in _channels.values) {
      if (!active || !channel.active) continue;
      for (final sub in channel._subscriptions.values) {
        if (sub.closed ||
            channel._pausedPublications.contains(sub.publication)) {
          continue;
        }
        final receiver = sub.receiver;
        if (receiver is! _FlutterWebRtcReceiver) continue;
        final track = receiver.source;
        if (track == null || !track.enabled || track.peerConnectionId.isEmpty) {
          continue;
        }
        yield (
          participantId: sub.participantId,
          kind: channel.kind,
          id: track.id,
          peer: track.peerConnectionId,
        );
      }
    }
  }

  bool hasRemoteVideo(String participantId) =>
      _video?.hasRemoteVideo(participantId) ?? false;
  Set<String> get subscribedParticipants =>
      _video?.subscribedParticipants ?? const {};
  void setViewport({
    Set<String>? visibleParticipantIds,
    String? highPriorityParticipantId,
  }) {
    _visible = visibleParticipantIds;
    _priority = highPriorityParticipantId;
    _video?.setViewport(
      visibleParticipantIds: _visible,
      highPriorityParticipantId: _priority,
    );
  }

  Future<void> _ice(int epoch) async {
    Map<String, dynamic> ice;
    try {
      ice = await api.send('ICE_CONFIG');
    } catch (_) {
      if (fetchHttpIce != null) {
        try {
          ice = await fetchHttpIce!();
        } catch (_) {
          ice = const {'iceServers': <dynamic>[]};
        }
      } else {
        ice = const {'iceServers': <dynamic>[]};
      }
    }
    if (epoch != _epoch) return;
    final servers = ice['iceServers'];
    _iceServers = servers is List ? servers : [];
    for (final channel in _channels.values) {
      channel._iceServers = _iceServers;
    }
    final ttl = ice['ttlSeconds'];
    if (ttl is int && ttl > 0) {
      _refresh?.cancel();
      _refresh = Timer(Duration(seconds: (ttl * .9).ceil()), () async {
        try {
          await _ice(epoch);
        } catch (_) {
          if (epoch == _epoch) {
            onReceiveError?.call('Không cập nhật được cấu hình ICE.');
          }
        }
      });
    }
  }

  Future<void> join(String self, bool direct) async {
    final epoch = ++_epoch;
    _direct = direct;
    await _ice(epoch);
    if (epoch != _epoch) return;
    final watch = await api.send('MEDIA_WATCH');
    if (epoch != _epoch) return;
    for (final kind in ['VIDEO', 'AUDIO', 'SCREEN', 'SCREEN_AUDIO']) {
      final gateway = kind == 'VIDEO' ? remoteGateway : null;
      _channels[kind] =
          _Channel(
              kind,
              api,
              gateway ??
                  _DefaultRemoteVideoGateway(kind.endsWith('AUDIO'), relay),
              onChanged,
              onReceiveError,
            )
            .._self = self
            .._direct = direct
            .._iceServers = _iceServers
            ..active = true;
    }
    _video!.setViewport(
      visibleParticipantIds: _visible,
      highPriorityParticipantId: _priority,
    );
    active = true;
    final earlier = _snapshot;
    final rev = watch['revision'] as int? ?? 0;
    final initialBody = earlier != null && rev <= _revision ? earlier : watch;
    if (initialBody['sources'] is Map) {
      sources(initialBody);
    } else {
      // Nếu MEDIA_REPLY chỉ xác nhận đăng ký mà chưa đính kèm sources,
      // hỏi thêm VIDEO_STATE / AUDIO_STATE để bắt kịp các thành viên đã phát từ trước.
      unawaited(_probeInitialKindStates(epoch));
    }
  }

  Future<void> _probeInitialKindStates(int epoch) async {
    for (final kind in const ['VIDEO', 'AUDIO', 'SCREEN', 'SCREEN_AUDIO']) {
      if (!active || epoch != _epoch) return;
      try {
        final state = await api.send('${kind}_STATE');
        if (!active || epoch != _epoch) return;
        final rawSources = state['sources'];
        if (rawSources is Map) {
          final ch = _channels[kind];
          if (ch != null && ch._remoteSources.isEmpty) {
            final wrapped = rawSources.containsKey(kind)
                ? rawSources
                : <String, dynamic>{kind: rawSources};
            ch.sources({
              'sources': wrapped,
              if (state['pausedSources'] != null)
                'pausedSources': state['pausedSources'],
            });
          }
        }
      } catch (_) {}
    }
  }

  void sources(CameraMessage body) {
    if (body['sources'] is! Map) return;
    final revision = body['revision'] as int? ?? 0;
    if (revision < _revision) return;
    _revision = revision;
    if (!active) {
      _snapshot = body;
      return;
    }
    _snapshot = null;
    for (final channel in _channels.values) {
      channel.sources(body);
    }
  }

  Future<bool> publish(
    String kind,
    MediaStream input, {
    String? screenPublication,
  }) async {
    if (!active) return false;
    return publisher.publish(
      kind,
      input,
      _iceServers,
      direct: _direct,
      relay: relay,
      screenPublication: screenPublication,
    );
  }

  void stop(String kind) => publisher.stop(kind);
  Future<void> handleDirectAnswer(CameraMessage body) async {
    if (active && _direct) await publisher.directAnswer(body);
  }

  void leaveMedia() {
    _epoch++;
    active = false;
    _refresh?.cancel();
    _revision = -1;
    _snapshot = null;
    publisher.close();
    for (final channel in _channels.values) {
      channel.close();
    }
    _channels.clear();
    onChanged?.call();
  }

  void reset() => leaveMedia();
}

/// Shared negotiation and teardown for a single kind of room media.
class _Channel {
  _Channel(
    this.kind,
    this.api,
    this._remoteGateway,
    this.onChanged,
    this.onReceiveError,
  );
  final String kind;
  bool get visual => kind == 'VIDEO' || kind == 'SCREEN';
  bool limited = false;
  static const int maxConcurrentVideoSubscriptions = 12;
  static const int _unsubscribeBatchLimit = 6;

  final MediaApi api;
  final RemoteVideoGateway _remoteGateway;
  final VoidCallback? onChanged;
  final void Function(String message)? onReceiveError;

  int _epoch = 0;

  String? _self;
  bool _direct = false;
  List<dynamic> _iceServers = const [];
  Map<String, String> _remoteSources = const {};
  Set<String> _pausedPublications = const {};
  Set<String>? _visibleParticipantIds;
  String? _highPriorityParticipantId;

  final Map<String, _ActiveSubscription> _subscriptions = {};

  bool active = false;

  RTCVideoRenderer? get firstRenderer => _subscriptions.values
      .where(
        (s) =>
            s.receiver?.hasVideoTrack == true &&
            !_pausedPublications.contains(s.publication),
      )
      .firstOrNull
      ?.receiver
      ?.renderer;

  String? get firstParticipantId {
    final activeSub = _subscriptions.values
        .where((s) => !s.closed && !_pausedPublications.contains(s.publication))
        .firstOrNull;
    if (activeSub != null) return activeSub.participantId;
    for (final entry in _remoteSources.entries) {
      if (entry.key != _self && !_pausedPublications.contains(entry.value)) {
        return entry.key;
      }
    }
    return null;
  }

  bool get hasAnyActiveTrack => _subscriptions.values.any(
    (s) =>
        !s.closed &&
        s.receiver?.hasVideoTrack == true &&
        !_pausedPublications.contains(s.publication),
  );

  /// Trả về `RTCVideoRenderer` của thành viên khác nếu đã nhận được luồng video.
  RTCVideoRenderer? rendererFor(String participantId) {
    final sub = _subscriptions[participantId];
    if (sub == null || sub.closed) return null;
    return sub.receiver?.renderer;
  }

  /// Kiểm tra thành viên khác đã có track video sẵn sàng hiển thị (hoặc ở chế độ test) chưa.
  bool hasRemoteVideo(String participantId) {
    final sub = _subscriptions[participantId];
    if (sub == null || sub.closed) return false;
    if (_pausedPublications.contains(sub.publication)) return false;
    return sub.receiver?.hasVideoTrack ?? false;
  }

  /// Danh sách `participantId` hiện đang có phiên subscribe hoạt động.
  Set<String> get subscribedParticipants =>
      Set.unmodifiable(_subscriptions.keys);

  /// Cập nhật tập thành viên đang hiển thị trên bố cục lưới hiện tại và ô ưu tiên chất lượng `high`.
  void setViewport({
    Set<String>? visibleParticipantIds,
    String? highPriorityParticipantId,
  }) {
    final sameVisible =
        (_visibleParticipantIds == null && visibleParticipantIds == null) ||
        (_visibleParticipantIds != null &&
            visibleParticipantIds != null &&
            setEquals(_visibleParticipantIds, visibleParticipantIds));
    final sameHigh = _highPriorityParticipantId == highPriorityParticipantId;
    if (sameVisible && sameHigh) return;

    _visibleParticipantIds = visibleParticipantIds == null
        ? null
        : Set.unmodifiable(visibleParticipantIds);
    _highPriorityParticipantId = highPriorityParticipantId;

    if (active) {
      _reconcileSubscriptions();
    }
  }

  /// Cập nhật bảng nguồn `MEDIA_SOURCES` từ máy chủ và đồng bộ các kết nối `VIDEO_SUBSCRIBE`.
  void sources(CameraMessage body) {
    if (body['sources'] is Map) {
      final rawVideo = (body['sources'] as Map)[kind];
      final nextSources = <String, String>{};
      if (rawVideo is Map) {
        for (final entry in rawVideo.entries) {
          final key = entry.key;
          final val = entry.value;
          if (key is String && val is String && val.isNotEmpty) {
            nextSources[key] = val;
          }
        }
      }
      _remoteSources = Map.unmodifiable(nextSources);

      final paused = <String>{};
      final rawPaused = body['pausedSources'];
      if (rawPaused is Map && rawPaused[kind] is Map) {
        paused.addAll((rawPaused[kind] as Map).values.whereType<String>());
      } else if (rawPaused is Map && rawPaused[kind] is Iterable) {
        for (final item in rawPaused[kind] as Iterable) {
          if (item is String) paused.add(item);
        }
      } else if (rawPaused is Iterable) {
        for (final item in rawPaused) {
          if (item is String) paused.add(item);
        }
      }
      if (!setEquals(_pausedPublications, paused)) {
        _pausedPublications = Set.unmodifiable(paused);
        onChanged?.call();
      }
    }

    if (active) {
      _reconcileSubscriptions();
    }
  }

  String _desiredLayerFor(String participantId, int totalDesired) {
    if (limited && !_direct && kind == 'VIDEO') return 'low';
    if (!visual || _direct || totalDesired <= 1) return 'high';
    if (_highPriorityParticipantId != null) {
      return participantId == _highPriorityParticipantId ? 'high' : 'low';
    }
    return 'high';
  }

  void _reconcileSubscriptions() {
    final selfId = _self;
    final desired = <String, String>{};
    for (final entry in _remoteSources.entries) {
      if (entry.key == selfId) continue;
      if (_visibleParticipantIds != null &&
          !_visibleParticipantIds!.contains(entry.key)) {
        continue;
      }
      desired[entry.key] = entry.value;
      if (kind == 'SCREEN' ||
          kind == 'SCREEN_AUDIO' ||
          (kind == 'VIDEO' &&
              desired.length >= maxConcurrentVideoSubscriptions)) {
        break;
      }
    }

    // 1. Hủy các subscription không còn trong danh sách hiển thị hoặc đã đổi publication.
    final toUnsubscribeTransports = <String>[];
    final staleKeys = <String>[];
    for (final entry in _subscriptions.entries) {
      final pid = entry.key;
      final sub = entry.value;
      final wantedPub = desired[pid];
      if (wantedPub == null || wantedPub != sub.publication) {
        staleKeys.add(pid);
        sub.closed = true;
        if (!_direct && sub.transport != null && sub.transport!.isNotEmpty) {
          toUnsubscribeTransports.add(sub.transport!);
        }
        unawaited(sub.receiver?.dispose());
      }
    }
    for (final key in staleKeys) {
      _subscriptions.remove(key);
    }
    if (toUnsubscribeTransports.isNotEmpty) {
      unawaited(_sendUnsubscribeBatches(toUnsubscribeTransports));
    }

    // 2. Mở mới hoặc cập nhật VIDEO_LAYER cho các thành viên đang hiển thị.
    bool changed = staleKeys.isNotEmpty;
    for (final entry in desired.entries) {
      final pid = entry.key;
      final pub = entry.value;
      final layer = _desiredLayerFor(pid, desired.length);
      final existing = _subscriptions[pid];
      if (existing != null) {
        if (!_direct &&
            existing.layer != layer &&
            existing.transport != null &&
            !existing.negotiating) {
          existing.layer = layer;
          unawaited(_updateLayer(existing.transport!, layer));
        } else {
          existing.layer = layer;
        }
        continue;
      }

      final nextSub = _ActiveSubscription(
        participantId: pid,
        publication: pub,
        layer: layer,
      );
      _subscriptions[pid] = nextSub;
      changed = true;
      unawaited(_startSubscription(nextSub, _epoch));
    }

    if (changed) {
      onChanged?.call();
    }
  }

  Future<void> _startSubscription(_ActiveSubscription sub, int epoch) async {
    try {
      final receiver = await _remoteGateway.createReceiver(
        iceServers: _iceServers,
        onTrackReady: () {
          if (!sub.closed && epoch == _epoch) {
            onChanged?.call();
          }
        },
      );
      if (sub.closed || epoch != _epoch || !active) {
        await receiver.dispose();
        return;
      }
      sub.receiver = receiver;

      if (_direct) {
        final reply = await api.send('${kind}_SUBSCRIBE', {
          'source': sub.participantId,
          'publication': sub.publication,
          'sdp': 'direct',
        });
        if (sub.closed || epoch != _epoch || !active) {
          await receiver.dispose();
          return;
        }
        sub.transport = reply['transport'] as String?;
        final offerSdp = reply['sdp'] as String?;
        if (offerSdp == null || offerSdp.isEmpty) {
          throw StateError('Missing direct SDP offer');
        }
        final answerSdp = await receiver.acceptDirectOfferAndCreateAnswer(
          offerSdp,
        );
        if (sub.closed || epoch != _epoch || !active) {
          await receiver.dispose();
          return;
        }
        await api.send('DIRECT_ANSWER', {
          'publication': sub.publication,
          'sdp': answerSdp,
        });
        if (sub.closed || epoch != _epoch) return;
        sub.negotiating = false;
        onChanged?.call();
      } else {
        final initialLayer = sub.layer;
        final offerSdp = await receiver.createSfuOffer();
        if (sub.closed || epoch != _epoch || !active) {
          await receiver.dispose();
          return;
        }
        final reply = await api.send('${kind}_SUBSCRIBE', {
          'source': sub.participantId,
          'publication': sub.publication,
          'sdp': offerSdp,
          if (visual) 'layer': initialLayer,
        });
        final transport = reply['transport'] as String?;
        sub.transport = transport;
        if (sub.closed || epoch != _epoch || !active) {
          if (transport != null && transport.isNotEmpty) {
            unawaited(_sendUnsubscribeBatches([transport]));
          }
          await receiver.dispose();
          return;
        }
        final answerSdp = reply['sdp'] as String?;
        if (answerSdp == null || answerSdp.isEmpty) {
          throw StateError('Missing SFU SDP answer');
        }
        await receiver.applySfuAnswer(answerSdp);
        if (sub.closed || epoch != _epoch) return;
        sub.negotiating = false;
        // Nếu trong lúc đang đàm phán UI đổi ưu tiên layer, gửi bổ sung VIDEO_LAYER ngay.
        if (sub.layer != initialLayer &&
            transport != null &&
            transport.isNotEmpty) {
          unawaited(_updateLayer(transport, sub.layer));
        }
        onChanged?.call();
      }
    } catch (_) {
      if (!sub.closed && epoch == _epoch) {
        sub.closed = true;
        _subscriptions.remove(sub.participantId);
        if (!_direct && sub.transport != null) {
          unawaited(_sendUnsubscribeBatches([sub.transport!]));
        }
        await sub.receiver?.dispose();
        onReceiveError?.call(
          visual
              ? 'Không nhận được hình ảnh của thành viên.'
              : 'Không nhận được âm thanh của thành viên.',
        );
        onChanged?.call();
      }
    }
  }

  Future<void> _updateLayer(String transport, String layer) async {
    final epoch = _epoch;
    try {
      if (!active || epoch != _epoch) return;
      await api.send('${kind}_LAYER', {'transport': transport, 'layer': layer});
    } catch (_) {}
  }

  Future<void> _sendUnsubscribeBatches(List<String> transports) async {
    for (int i = 0; i < transports.length; i += _unsubscribeBatchLimit) {
      final end = (i + _unsubscribeBatchLimit < transports.length)
          ? i + _unsubscribeBatchLimit
          : transports.length;
      final chunk = transports.sublist(i, end);
      try {
        await api.send('${kind}_UNSUBSCRIBE', {'transports': chunk});
      } catch (_) {}
    }
  }

  void close() {
    _epoch++;
    active = false;
    for (final sub in _subscriptions.values) {
      sub.closed = true;
      unawaited(sub.receiver?.dispose());
    }
    _subscriptions.clear();
  }
}
