/// Thông tin một thiết bị phần cứng (camera hoặc micro thu âm).
final class MediaDeviceOption {
  final String deviceId;
  final String label;
  final bool isFrontFacing;

  const MediaDeviceOption({
    required this.deviceId,
    required this.label,
    this.isFrontFacing = false,
  });

  factory MediaDeviceOption.fromJson(Map<String, dynamic> json) =>
      MediaDeviceOption(
        deviceId: (json['deviceId'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        isFrontFacing: (json['isFrontFacing'] as bool?) ?? false,
      );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'label': label,
    'isFrontFacing': isFrontFacing,
  };
}
