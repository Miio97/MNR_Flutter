import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../model/network_stats.dart';
import 'app_policy.dart';

typedef MediaPeer = ({
  String kind,
  String participant,
  bool sending,
  RTCPeerConnection pc,
});
typedef StreamSample = ({
  String kind,
  String participant,
  bool sending,
  NetworkStats stats,
});

enum CameraQuality {
  normal('Tiêu chuẩn', 1200000, 20, 1),
  reduced('Tiết kiệm', 480000, 15, 1.5),
  minimal('Ưu tiên thoại', 180000, 10, 2);

  const CameraQuality(this.label, this.bitrate, this.fps, this.scale);
  final String label;
  final int bitrate, fps;
  final double scale;
}

/// Change one step after sustained pressure. Recovery requires a longer stable interval.
class CameraPolicy {
  CameraQuality current = CameraQuality.normal;
  int _bad = 0, _good = 0;
  CameraQuality target(NetworkStats s) {
    final rate = s.availableBitrateBps;
    final bad =
        s.linkQuality == LinkQuality.weak ||
        (rate != null &&
            rate < (current == CameraQuality.normal ? 650000 : 300000)) ||
        s.limitation == 'cpu';
    final good =
        (s.linkQuality == LinkQuality.good ||
            s.linkQuality == LinkQuality.unknown) &&
        (rate != null
            ? rate > (current == CameraQuality.minimal ? 650000 : 1100000)
            : s.rttMs != null &&
                  s.lossPct != null &&
                  s.limitation != 'bandwidth');
    _bad = bad ? _bad + 1 : 0;
    _good = good && !bad ? _good + 1 : 0;
    if (_bad >= 2 || _good >= 5) {
      final index = (current.index + (_bad >= 2 ? 1 : -1)).clamp(0, 2);
      _bad = _good = 0;
      return CameraQuality.values[index];
    }
    return current;
  }
}

double? _number(Object? v) {
  final value = v is num ? v.toDouble() : double.tryParse('$v');
  return value != null && value.isFinite && value >= 0 ? value : null;
}

class StreamMeter {
  String? _source;
  double? _time, _bytes, _lost, _packets, _dropped, _energy, _duration;
  double? level;
  NetworkStats read(
    List<StatsReport> reports,
    double seconds, {
    required bool sending,
  }) {
    Map find(String type) =>
        reports.where((r) => r.type == type).firstOrNull?.values ?? const {};
    final transport = find('transport');
    final pair =
        reports
            .where(
              (r) =>
                  r.type == 'candidate-pair' &&
                  (r.id == transport['selectedCandidatePairId'] ||
                      (transport['selectedCandidatePairId'] == null &&
                          r.values['state'] == 'succeeded' &&
                          (r.values['nominated'] == true ||
                              r.values['selected'] == true))),
            )
            .firstOrNull
            ?.values ??
        const {};
    final rtp = reports
        .where((r) => r.type == (sending ? 'outbound-rtp' : 'inbound-rtp'))
        .firstOrNull;
    final flow = rtp?.values ?? const {};
    final quality = sending ? find('remote-inbound-rtp') : flow;
    final source = sending ? find('media-source') : flow;
    final elapsed = _time == null || _source != rtp?.id
        ? 0.0
        : seconds - _time!;
    double? delta(double? v, double? before) =>
        elapsed > 0 && v != null && before != null && v >= before
        ? v - before
        : null;
    final bytes = _number(flow[sending ? 'bytesSent' : 'bytesReceived']);
    final packets = _number(quality['packetsReceived']);
    final lost = _number(quality['packetsLost']);
    final dropped = _number(flow['framesDropped']);
    final b = delta(bytes, _bytes),
        p = delta(packets, _packets),
        l = delta(lost, _lost),
        d = delta(dropped, _dropped);
    final fraction = _number(quality['fractionLost']);
    final energy = _number(source['totalAudioEnergy']),
        duration = _number(source['totalSamplesDuration']);
    final e = delta(energy, _energy), t = delta(duration, _duration);
    level =
        (_number(source['audioLevel']) ??
                (e != null && t != null && t > 0 ? math.sqrt(e / t) : null))
            ?.clamp(0.0, 1.0);
    _source = rtp?.id;
    _time = seconds;
    _bytes = bytes;
    _lost = lost;
    _packets = packets;
    _dropped = dropped;
    _energy = energy;
    _duration = duration;
    final rtt =
        _number(pair['currentRoundTripTime']) ??
        _number(quality['roundTripTime']);
    return NetworkStats(
      bitrateBps: b == null ? null : 8 * b / elapsed,
      availableBitrateBps: _number(
        pair[sending ? 'availableOutgoingBitrate' : 'availableIncomingBitrate'],
      ),
      lossPct: p != null && l != null && p + l > 0
          ? 100 * l / (p + l)
          : fraction == null
          ? null
          : 100 * fraction,
      rttMs: rtt == null ? null : rtt * 1000,
      jitterMs: _number(quality['jitter']) == null
          ? null
          : _number(quality['jitter'])! * 1000,
      fps: _number(flow['framesPerSecond']),
      droppedFps: d == null ? null : d / elapsed,
      width: _number(flow['frameWidth'])?.toInt(),
      height: _number(flow['frameHeight'])?.toInt(),
      limitation: flow['qualityLimitationReason']?.toString(),
      connectionState: pair['state']?.toString(),
    );
  }
}

/// Collect only from active WebRTC peers. No additional microphone or network probe.
class AdaptiveVideoService {
  AdaptiveVideoService(
    this.peers,
    this.changed,
    this.reportSpeech, {
    this.limitIncoming,
    this.limits,
  });
  final void Function(bool)? limitIncoming;
  final AppPolicy Function()? limits;
  (int, int, double)? _applied;
  CameraPolicy _incoming = CameraPolicy();
  final List<MediaPeer> Function() peers;
  final void Function() changed;
  final Future<void> Function(double) reportSpeech;
  final _clock = Stopwatch()..start();
  final _meters = <MediaPeer, StreamMeter>{};
  final _samples = <MediaPeer, NetworkStats>{};
  NetworkStats get linkStats => NetworkStats.worstLink(_samples.values);
  final _speaking = <String, double>{};
  bool speaking(String id) => _speaking.containsKey(id);
  String? get loudest => _speaking.keys.firstOrNull;
  List<StreamSample> get samples => [
    for (final e in _samples.entries)
      (
        kind: e.key.kind,
        participant: e.key.participant,
        sending: e.key.sending,
        stats: e.value,
      ),
  ];
  Timer? _timer;
  bool _reading = false, _reporting = false, _wasSpeaking = false;
  int _tick = 0;
  RTCPeerConnection? _camera;
  CameraPolicy _policy = CameraPolicy();
  CameraQuality get quality => _policy.current;
  bool unsupported = false;

  void start() {
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 700),
      (_) => unawaited(_poll()),
    );
  }

  Future<void> _speech(double level) async {
    if (_reporting || (!_wasSpeaking && level < .025)) return;
    _reporting = true;
    try {
      await reportSpeech(level);
      _wasSpeaking = level >= .025;
    } catch (_) {
      // The server expires stale levels independently.
    } finally {
      _reporting = false;
    }
  }

  Future<void> _adapt(RTCPeerConnection pc, NetworkStats stats) async {
    final policy = _policy;
    final target = policy.target(stats);
    final cap = limits?.call() ?? const AppPolicy();
    final settings = (
      math.min(target.bitrate, cap.kbps * 1000),
      math.min(target.fps, cap.fps),
      math.max(target.scale, 480 / cap.height),
    );
    if (settings == _applied) {
      policy.current = target;
      return;
    }
    try {
      final senders = await pc.getSenders();
      if (pc != _camera || _timer == null) return;
      final sender = senders.firstWhere((s) => s.track?.kind == 'video');
      final parameters = sender.parameters;
      final encodings = parameters.encodings;
      if (encodings == null || encodings.isEmpty) {
        throw StateError('Missing encoding');
      }
      for (final e in encodings) {
        e.maxBitrate = settings.$1;
        e.maxFramerate = settings.$2;
        e.scaleResolutionDownBy = settings.$3;
      }
      if (!await sender.setParameters(parameters)) {
        throw StateError('Encoding rejected');
      }
      if (pc == _camera) {
        _applied = settings;
        policy.current = target;
        unsupported = false;
      }
    } catch (_) {
      if (pc == _camera) unsupported = true;
    }
  }

  Future<void> _poll() async {
    if (_reading || _timer == null) return;
    _reading = true;
    try {
      final list = peers();
      final full = (_tick++ % 3) == 0;
      final camera = list
          .where((p) => p.sending && p.kind == 'VIDEO')
          .firstOrNull
          ?.pc;
      if (camera != _camera) {
        _camera = camera;
        _applied = null;
        _policy = CameraPolicy();
        unsupported = false;
      }
      final hadSamples = _samples.isNotEmpty;
      _samples.removeWhere((p, _) => !list.contains(p));
      _meters.removeWhere((p, _) => !list.contains(p));
      final levels = <String, double>{};
      double mic = 0;
      await Future.wait([
        for (final peer in list)
          if (full || peer.kind == 'AUDIO')
            () async {
              try {
                final reports = await peer.pc.getStats().timeout(
                  const Duration(seconds: 2),
                );
                if (_timer == null || !peers().contains(peer)) return;
                final meter = _meters.putIfAbsent(peer, StreamMeter.new);
                final sample = meter.read(
                  reports,
                  _clock.elapsedMilliseconds / 1000,
                  sending: peer.sending,
                );
                _samples[peer] = sample;
                if (peer.kind == 'AUDIO') {
                  final level = meter.level ?? 0;
                  if (peer.sending) mic = level;
                  if (level >= .025) levels[peer.participant] = level;
                }
                if (peer.pc == _camera) await _adapt(peer.pc, sample);
              } catch (_) {
                _samples.remove(peer);
              }
            }(),
      ]);
      if (_timer == null) return;
      unawaited(_speech(mic));
      if (full && limitIncoming != null) {
        final incoming = _samples.entries
            .where((e) => !e.key.sending && e.key.kind == 'VIDEO')
            .map((e) => e.value)
            .toList();
        if (incoming.isEmpty) {
          _incoming = CameraPolicy();
        } else {
          final summary = NetworkStats.worstLink(incoming);
          _incoming.current = _incoming.target(summary);
        }
        limitIncoming!(_incoming.current != CameraQuality.normal);
      }
      final before = _speaking.keys.join(',');
      final ordered = levels.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      _speaking
        ..clear()
        ..addEntries(ordered);
      if (before != _speaking.keys.join(',') ||
          hadSamples != _samples.isNotEmpty ||
          (full && (hadSamples || _samples.isNotEmpty))) {
        changed();
      }
    } finally {
      _reading = false;
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _camera = null;
    _speaking.clear();
    _meters.clear();
    _samples.clear();
  }
}
