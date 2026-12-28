import 'dart:math' as math;

enum LinkQuality { unknown, good, fair, weak }

/// Một mẫu cho một chiều của một luồng WebRTC. Chỉ xử lý trên thiết bị.
/// Số đo thiếu hoặc ngoài miền hợp lệ là null, khác với giá trị đo bằng 0.
final class NetworkStats {
  final double? rttMs;
  final double? jitterMs;
  final double? lossPct;
  final double? bitrateBps;
  final double? availableBitrateBps;
  final double? fps;
  final double? droppedFps;
  final int? width;
  final int? height;
  final String? profile;
  final String? limitation;
  final String? connectionState;

  NetworkStats({
    num? rttMs,
    num? jitterMs,
    num? lossPct,
    num? bitrateBps,
    num? availableBitrateBps,
    num? fps,
    num? droppedFps,
    int? width,
    int? height,
    this.profile,
    this.limitation,
    this.connectionState,
  }) : rttMs = _metric(rttMs, 60000),
       jitterMs = _metric(jitterMs, 10000),
       lossPct = _metric(lossPct, 100),
       bitrateBps = _metric(bitrateBps, 1000000000),
       availableBitrateBps = _metric(availableBitrateBps, 1000000000),
       fps = _metric(fps, 240),
       droppedFps = _metric(droppedFps, 240),
       width = _dimension(width),
       height = _dimension(height);

  static double? _metric(num? value, int max) =>
      value != null && value.isFinite && value >= 0 && value <= max
      ? value.toDouble()
      : null;

  static int? _dimension(int? n) => n != null && n > 0 && n <= 7680 ? n : null;

  double? get bitrateKbps => bitrateBps == null ? null : bitrateBps! / 1000;

  /// Tổng hợp theo chỉ số cao nhất để không che lấp một luồng đang gián đoạn.
  /// Không cộng bitrate hay suy ra chất lượng mạng từ tốc độ khung hình.
  factory NetworkStats.worstLink(Iterable<NetworkStats> samples) {
    double? worst(double? Function(NetworkStats) select) {
      final values = samples.map(select).whereType<double>();
      return values.isEmpty ? null : values.reduce(math.max);
    }

    return NetworkStats(
      lossPct: worst((s) => s.lossPct),
      rttMs: worst((s) => s.rttMs),
      jitterMs: worst((s) => s.jitterMs),
    );
  }

  LinkQuality get linkQuality {
    if (lossPct == null && rttMs == null && jitterMs == null) {
      return LinkQuality.unknown;
    }
    if ((lossPct ?? 0) >= 5 || (rttMs ?? 0) > 450 || (jitterMs ?? 0) > 80) {
      return LinkQuality.weak;
    }
    if ((lossPct ?? 0) >= 2 || (rttMs ?? 0) >= 220 || (jitterMs ?? 0) >= 35) {
      return LinkQuality.fair;
    }
    return LinkQuality.good;
  }

  factory NetworkStats.fromJson(Map<String, dynamic> json) => NetworkStats(
    rttMs: json['rttMs'] as num?,
    jitterMs: json['jitterMs'] as num?,
    lossPct: json['lossPct'] as num?,
    // meeting_io.js gọi trường này là bitrate, cũng tính bằng bit/giây.
    bitrateBps: (json['bitrateBps'] ?? json['bitrate']) as num?,
    availableBitrateBps: json['availableBitrateBps'] as num?,
    fps: json['fps'] as num?,
    droppedFps: json['droppedFps'] as num?,
    width: json['width'] as int?,
    height: json['height'] as int?,
    profile: json['profile'] as String?,
    limitation: json['limitation'] as String?,
    connectionState: json['connectionState'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'rttMs': ?rttMs,
    'jitterMs': ?jitterMs,
    'lossPct': ?lossPct,
    'bitrateBps': ?bitrateBps,
    'availableBitrateBps': ?availableBitrateBps,
    'fps': ?fps,
    'droppedFps': ?droppedFps,
    'width': ?width,
    'height': ?height,
    'profile': ?profile,
    'limitation': ?limitation,
    'connectionState': ?connectionState,
  };
}
