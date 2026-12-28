import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/ui/components/network_indicator.dart';
import 'package:mnr_flutter/ui/overlays/network_stats_overlay.dart';
import 'package:mnr_flutter/services/adaptive_video_service.dart';
import 'package:mnr_flutter/model/network_stats.dart';

class _Video extends Fake implements MediaStreamTrack {
  @override
  String get kind => 'video';
}

class _Sender extends Fake implements RTCRtpSender {
  @override
  final track = _Video();
  @override
  final parameters = RTCRtpParameters(encodings: [RTCRtpEncoding()]);
  int updates = 0;
  @override
  Future<bool> setParameters(RTCRtpParameters parameters) async {
    updates++;
    return true;
  }
}

class _Peer extends Fake implements RTCPeerConnection {
  final sender = _Sender();
  double level = .12;
  @override
  Future<List<RTCRtpSender>> getSenders() async => [sender];
  @override
  Future<List<StatsReport>> getStats([MediaStreamTrack? track]) async => [
    StatsReport('source', 'media-source', 0, {'audioLevel': level}),
    StatsReport('peer', 'remote-inbound-rtp', 0, {'roundTripTime': .6}),
    StatsReport('incoming', 'inbound-rtp', 0, {'jitter': .1}),
  ];
}

void main() {
  test(
    'Tóm tắt theo chỉ số xấu nhất, không đánh giá mạng qua FPS hoặc CPU',
    () {
      expect(NetworkStats.worstLink([]).linkQuality, LinkQuality.unknown);
      expect(
        NetworkStats(fps: 2, limitation: 'cpu').linkQuality,
        LinkQuality.unknown,
      );
      expect(NetworkStats(lossPct: 0).linkQuality, LinkQuality.good);
      expect(NetworkStats(rttMs: 220).linkQuality, LinkQuality.fair);
      expect(NetworkStats(jitterMs: 35).linkQuality, LinkQuality.fair);
      expect(NetworkStats(lossPct: 2).linkQuality, LinkQuality.fair);
      expect(NetworkStats(jitterMs: 81).linkQuality, LinkQuality.weak);
      expect(NetworkStats(rttMs: 451).linkQuality, LinkQuality.weak);
      final link = NetworkStats.worstLink([
        NetworkStats(rttMs: 57, lossPct: 0),
        NetworkStats(rttMs: 28, lossPct: 5),
      ]);
      expect(link.linkQuality, LinkQuality.weak);
      expect(link.rttMs, 57);
      expect(link.lossPct, 5);
      expect(link.jitterMs, isNull);
    },
  );

  testWidgets('Đầu phòng chỉ hiện vạch sóng và mở thống kê khi chạm', (
    t,
  ) async {
    var opened = false;
    Future<void> show(NetworkStats? stats) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              NetworkIndicator(stats: stats, onTap: () => opened = true),
            ],
          ),
        ),
      ),
    );
    LinkQuality shown() =>
        t.widget<NetworkBars>(find.byType(NetworkBars)).quality;
    await show(null);
    expect(shown(), LinkQuality.unknown);
    await show(NetworkStats(rttMs: 49.7));
    expect(shown(), LinkQuality.good);
    expect(find.text('50 ms'), findsNothing);
    await show(NetworkStats(rttMs: 305));
    expect(shown(), LinkQuality.fair);
    await show(NetworkStats(rttMs: 35, lossPct: 6));
    expect(shown(), LinkQuality.weak);
    expect(
      find.descendant(
        of: find.byType(NetworkIndicator),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    await t.tap(find.byTooltip('Chất lượng mạng'));
    expect(opened, isTrue);
  });
  testWidgets('Thống kê chỉ hiện các chỉ số kết nối đo được', (t) async {
    Future<void> show(NetworkStats stats) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 260, child: NetworkStatsOverlay(stats)),
        ),
      ),
    );
    await show(
      NetworkStats(
        rttMs: 49.7,
        jitterMs: 5,
        lossPct: 6,
        bitrateBps: 300000,
        fps: 30,
      ),
    );
    for (final text in [
      'Kết nối yếu',
      'Độ trễ',
      '50 ms',
      'Dao động',
      '5.0 ms',
      'Mất gói',
      '6.0%',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('FPS'), findsNothing);
    expect(find.textContaining('kb/s'), findsNothing);
    await show(NetworkStats(rttMs: 80));
    expect(find.text('80 ms'), findsOneWidget);
    expect(find.text('Dao động'), findsNothing);
    expect(find.text('Mất gói'), findsNothing);
    await show(NetworkStats(fps: 24));
    expect(find.textContaining('Chưa có số liệu'), findsOneWidget);
  });
  testWidgets(
    'Chỉ điều chỉnh camera, ưu tiên thoại, dừng gửi khi tắt mic và rời phòng',
    (t) async {
      final camera = _Peer(), mic = _Peer(), share = _Peer(), guest = _Peer();
      final levels = <double>[], limits = <bool>[];
      final service = AdaptiveVideoService(
        () => [
          (kind: 'AUDIO', participant: 'self', sending: true, pc: mic),
          (kind: 'VIDEO', participant: 'self', sending: true, pc: camera),
          (kind: 'SCREEN', participant: 'self', sending: true, pc: share),
          (kind: 'VIDEO', participant: 'guest', sending: false, pc: guest),
        ],
        () {},
        (v) async {
          levels.add(v);
        },
        limitIncoming: limits.add,
      )..start();
      addTearDown(service.dispose);
      await t.pump(const Duration(milliseconds: 700));
      expect(service.speaking('self'), isTrue);
      expect(service.linkStats.linkQuality, LinkQuality.weak);
      expect(levels, [.12]);
      mic.level = 0;
      for (int i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 700));
      }
      expect(levels, [.12, 0]);
      expect(service.speaking('self'), isFalse);
      expect(service.quality, CameraQuality.reduced);
      expect(camera.sender.parameters.encodings!.single.maxBitrate, 480000);
      expect(
        mic.sender.updates + share.sender.updates + guest.sender.updates,
        0,
      );
      expect(limits.last, isTrue);
      service.dispose();
      mic.level = .5;
      await t.pump(const Duration(seconds: 3));
      expect(levels, hasLength(2));
      expect(service.samples, isEmpty);
      expect(service.linkStats.linkQuality, LinkQuality.unknown);
    },
  );
  test('Đo theo khoảng thời gian, bỏ số liệu của nguồn cũ và phân biệt thiếu với 0', () {
    final meter = StreamMeter();
    List<StatsReport> reports(int n, {String id = 'peer'}) => [
      StatsReport(id, 'inbound-rtp', 0, {
        'bytesReceived': 1000 * n,
        'packetsReceived': 98 * n,
        'packetsLost': 2 * n,
        'framesDropped': n,
        'framesPerSecond': 20,
        'jitter': .013,
        'audioLevel': .14,
      }),
      StatsReport('ice', 'candidate-pair', 0, {
        'nominated': true,
        'state': 'succeeded',
        'currentRoundTripTime': .18,
      }),
    ];
    expect(meter.read(reports(1), 1, sending: false).bitrateBps, isNull);
    final measured = meter.read(reports(2), 3, sending: false);
    expect(measured.bitrateBps, 4000);
    expect(measured.jitterMs, 13);
    expect(measured.lossPct, 2);
    expect(measured.droppedFps, .5);
    expect(measured.rttMs, 180);
    expect(meter.level, .14);
    expect(meter.read(reports(2), 4, sending: false).bitrateBps, 0);
    expect(meter.read(reports(1), 5, sending: false).bitrateBps, isNull);
    expect(
      meter.read(reports(3, id: 'other'), 7, sending: false).bitrateBps,
      isNull,
    );
    expect(meter.read([], 8, sending: false).fps, isNull);
  });

  test(
    'Đo micro từ năng lượng và thời lượng khi thiết bị thiếu audioLevel',
    () {
      final meter = StreamMeter();
      for (int i = 1; i <= 2; i++) {
        meter.read(
          [
            StatsReport('source', 'media-source', 0, {
              'totalAudioEnergy': i * .04,
              'totalSamplesDuration': i,
            }),
          ],
          i.toDouble(),
          sending: true,
        );
      }
      expect(meter.level, closeTo(.2, .001));
    },
  );

  test(
    'Chỉ hạ camera khi nghẽn kéo dài, phục hồi từng bước và bỏ qua mẫu trống',
    () {
      final policy = CameraPolicy();
      final weak = NetworkStats(lossPct: 8),
          good = NetworkStats(
            lossPct: 0,
            rttMs: 50,
            availableBitrateBps: 2000000,
          );
      CameraQuality apply(NetworkStats sample) =>
          policy.current = policy.target(sample);
      expect(apply(weak), CameraQuality.normal);
      expect(apply(good), CameraQuality.normal);
      apply(weak);
      expect(apply(weak), CameraQuality.reduced);
      apply(weak);
      expect(apply(weak), CameraQuality.minimal);
      for (int i = 0; i < 6; i++) {
        expect(apply(NetworkStats()), CameraQuality.minimal);
      }
      for (int i = 0; i < 4; i++) {
        expect(apply(good), CameraQuality.minimal);
      }
      expect(apply(good), CameraQuality.reduced);
      for (int i = 0; i < 5; i++) {
        apply(good);
      }
      expect(policy.current, CameraQuality.normal);
    },
  );
}
