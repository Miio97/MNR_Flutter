/// Model và tiện ích đặt tên, chuẩn hóa tìm kiếm cho bản ghi cuộc họp cục bộ.
library;

import 'dart:convert';

/// Nguồn của video trong danh sách Bản ghi.
enum RecordingSource {
  /// Video do ứng dụng quản lý trong thư mục riêng của tài khoản.
  managed('managed', 'Bản ghi cuộc họp'),

  /// Video mở từ bên ngoài qua trình chọn tệp hệ thống (chỉ giữ trong phiên).
  external('external', 'Từ thiết bị');

  const RecordingSource(this.code, this.label);

  final String code;
  final String label;

  static RecordingSource fromCode(String? code) => switch (code) {
    'external' => RecordingSource.external,
    _ => RecordingSource.managed,
  };
}

/// Thông tin một bản ghi cuộc họp trên thiết bị.
final class RecordingModel {
  const RecordingModel({
    required this.id,
    this.meetingId,
    required this.meetingName,
    required this.fileName,
    required this.filePath,
    this.thumbnailPath,
    required this.recordedAt,
    required this.duration,
    required this.fileSize,
    required this.ownerId,
    this.source = RecordingSource.managed,
    this.width,
    this.height,
    this.isMissing = false,
    this.isCorrupted = false,
  });

  factory RecordingModel.fromJson(Map<String, dynamic> json) {
    final size = json['fileSize'] as int;
    final durationMs = json['durationMs'] as int? ?? 0;
    if (size < 0) {
      throw const FormatException('Invalid fileSize');
    }
    if (durationMs < 0) {
      throw const FormatException('Invalid durationMs');
    }
    final width = json['width'] as int?;
    final height = json['height'] as int?;
    return RecordingModel(
      id: json['id'] as String,
      meetingId: json['meetingId'] as String?,
      meetingName: json['meetingName'] as String,
      fileName: json['fileName'] as String,
      filePath: json['filePath'] as String,
      thumbnailPath: json['thumbnailPath'] as String?,
      recordedAt: DateTime.parse(json['recordedAt'] as String).toUtc(),
      duration: Duration(milliseconds: durationMs),
      fileSize: size,
      ownerId: json['ownerId'] as int,
      source: RecordingSource.fromCode(json['source'] as String?),
      width: (width != null && width > 0) ? width : null,
      height: (height != null && height > 0) ? height : null,
      isMissing: json['isMissing'] as bool? ?? false,
      isCorrupted: json['isCorrupted'] as bool? ?? false,
    );
  }

  final String id;
  final String? meetingId;
  final String meetingName;
  final String fileName;
  final String filePath;
  final String? thumbnailPath;
  final DateTime recordedAt;
  final Duration duration;
  final int fileSize;
  final int ownerId;
  final RecordingSource source;
  final int? width;
  final int? height;
  final bool isMissing;
  final bool isCorrupted;

  bool get isManaged => source == RecordingSource.managed;
  bool get isExternal => source == RecordingSource.external;
  bool get canDelete => isManaged;
  bool get isPlayable => !isMissing && !isCorrupted;

  String? get resolutionLabel =>
      (width != null && height != null && width! > 0 && height! > 0)
      ? '$width×$height'
      : null;

  String get formattedDuration => formatDuration(duration);

  String get formattedFileSize => formatBytes(fileSize);

  String get formattedDate {
    final local = recordedAt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    return '$d/$m/${local.year}';
  }

  String get formattedTime {
    final local = recordedAt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$h:$min';
  }

  String get formattedDateTime => '$formattedDate · $formattedTime';

  static String formatDuration(Duration value) {
    if (value <= Duration.zero) return '--:--';
    final totalSeconds = value.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
    }
    final mb = kb / 1024;
    if (mb < 1024) {
      return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
    }
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  RecordingModel copyWith({
    String? id,
    String? meetingId,
    String? meetingName,
    String? fileName,
    String? filePath,
    String? thumbnailPath,
    bool clearThumbnail = false,
    DateTime? recordedAt,
    Duration? duration,
    int? fileSize,
    int? ownerId,
    RecordingSource? source,
    int? width,
    int? height,
    bool? isMissing,
    bool? isCorrupted,
  }) {
    return RecordingModel(
      id: id ?? this.id,
      meetingId: meetingId ?? this.meetingId,
      meetingName: meetingName ?? this.meetingName,
      fileName: fileName ?? this.fileName,
      filePath: filePath ?? this.filePath,
      thumbnailPath: clearThumbnail
          ? null
          : (thumbnailPath ?? this.thumbnailPath),
      recordedAt: recordedAt ?? this.recordedAt,
      duration: duration ?? this.duration,
      fileSize: fileSize ?? this.fileSize,
      ownerId: ownerId ?? this.ownerId,
      source: source ?? this.source,
      width: width ?? this.width,
      height: height ?? this.height,
      isMissing: isMissing ?? this.isMissing,
      isCorrupted: isCorrupted ?? this.isCorrupted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'meetingId': ?meetingId,
    'meetingName': meetingName,
    'fileName': fileName,
    'filePath': filePath,
    'thumbnailPath': ?thumbnailPath,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'durationMs': duration.inMilliseconds,
    'fileSize': fileSize,
    'ownerId': ownerId,
    'source': source.code,
    'width': ?width,
    'height': ?height,
    'isMissing': isMissing,
    'isCorrupted': isCorrupted,
  };
}

/// Quy ước đặt và phân tích tên tệp theo chuẩn Desktop: `TenCuocHop_yyyyMMdd_HHmmss_SSS.mp4`.
abstract final class RecordingFileName {
  static final RegExp _invalidChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final RegExp _multiUnderscore = RegExp(r'_{2,}');
  static final RegExp _desktopPattern = RegExp(
    r'^(.+)_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})_(\d{3})(?:_\d+)?\.mp4$',
    caseSensitive: false,
  );

  static String sanitizeMeetingName(String raw) {
    var cleaned = raw.trim().replaceAll(_invalidChars, '_');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
    cleaned = cleaned.replaceAll(_multiUnderscore, '_');
    cleaned = cleaned.replaceAll(RegExp(r'^[~._\s]+|[._\s]+$'), '');
    if (cleaned.isEmpty) return 'Cuộc họp';
    // Android giới hạn tên tệp theo byte. Chừa chỗ cho mốc giờ, hậu tố
    // trùng tên và đuôi tạm mà không cắt đôi ký tự Unicode của tên phòng.
    final title = StringBuffer();
    var bytes = 0;
    for (final rune in cleaned.runes) {
      final char = String.fromCharCode(rune);
      bytes += utf8.encode(char).length;
      if (bytes > 220 || title.length + char.length > 80) break;
      title.write(char);
    }
    return title.toString().trimRight();
  }

  static String build({
    required String meetingName,
    required DateTime recordedAt,
    int collisionIndex = 0,
  }) {
    final safeTitle = sanitizeMeetingName(meetingName);
    final local = recordedAt.toLocal();
    final yyyy = local.year.toString().padLeft(4, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    final sss = local.millisecond.toString().padLeft(3, '0');
    final suffix = collisionIndex > 0 ? '_$collisionIndex' : '';
    return '${safeTitle}_$yyyy$mm${dd}_$hh$min${ss}_$sss$suffix.mp4';
  }

  static ({String meetingName, DateTime? recordedAt}) parse(
    String fileName, {
    DateTime? fallbackTime,
  }) {
    final match = _desktopPattern.firstMatch(fileName.trim());
    if (match != null) {
      final rawName = match.group(1)!.trim();
      final year = int.tryParse(match.group(2)!);
      final month = int.tryParse(match.group(3)!);
      final day = int.tryParse(match.group(4)!);
      final hour = int.tryParse(match.group(5)!);
      final minute = int.tryParse(match.group(6)!);
      final second = int.tryParse(match.group(7)!);
      final ms = int.tryParse(match.group(8)!);
      if (year != null &&
          month != null &&
          month >= 1 &&
          month <= 12 &&
          day != null &&
          day >= 1 &&
          day <= 31 &&
          hour != null &&
          hour <= 23 &&
          minute != null &&
          minute <= 59 &&
          second != null &&
          second <= 59 &&
          ms != null) {
        final parsedTime = DateTime(
          year,
          month,
          day,
          hour,
          minute,
          second,
          ms,
        ).toUtc();
        return (
          meetingName: rawName.isEmpty ? 'Cuộc họp' : rawName,
          recordedAt: parsedTime,
        );
      }
    }
    final dot = fileName.lastIndexOf('.');
    final stem = (dot > 0 ? fileName.substring(0, dot) : fileName).trim();
    return (
      meetingName: stem.isEmpty ? 'Video đã chọn' : stem,
      recordedAt: fallbackTime?.toUtc(),
    );
  }
}

/// Bộ chuẩn hóa tiếng Việt không dấu và lọc bản ghi theo thời gian thực.
abstract final class RecordingSearch {
  static final RegExp _combiningMarks = RegExp(r'[\u0300-\u036f]');

  static const Map<String, String> _vietnameseMap = {
    'à': 'a',
    'á': 'a',
    'ạ': 'a',
    'ả': 'a',
    'ã': 'a',
    'â': 'a',
    'ầ': 'a',
    'ấ': 'a',
    'ậ': 'a',
    'ẩ': 'a',
    'ẫ': 'a',
    'ă': 'a',
    'ằ': 'a',
    'ắ': 'a',
    'ặ': 'a',
    'ẳ': 'a',
    'ẵ': 'a',
    'è': 'e',
    'é': 'e',
    'ẹ': 'e',
    'ẻ': 'e',
    'ẽ': 'e',
    'ê': 'e',
    'ề': 'e',
    'ế': 'e',
    'ệ': 'e',
    'ể': 'e',
    'ễ': 'e',
    'ì': 'i',
    'í': 'i',
    'ị': 'i',
    'ỉ': 'i',
    'ĩ': 'i',
    'ò': 'o',
    'ó': 'o',
    'ọ': 'o',
    'ỏ': 'o',
    'õ': 'o',
    'ô': 'o',
    'ồ': 'o',
    'ố': 'o',
    'ộ': 'o',
    'ổ': 'o',
    'ỗ': 'o',
    'ơ': 'o',
    'ờ': 'o',
    'ớ': 'o',
    'ợ': 'o',
    'ở': 'o',
    'ỡ': 'o',
    'ù': 'u',
    'ú': 'u',
    'ụ': 'u',
    'ủ': 'u',
    'ũ': 'u',
    'ư': 'u',
    'ừ': 'u',
    'ứ': 'u',
    'ự': 'u',
    'ử': 'u',
    'ữ': 'u',
    'ỳ': 'y',
    'ý': 'y',
    'ỵ': 'y',
    'ỷ': 'y',
    'ỹ': 'y',
    'đ': 'd',
  };

  /// Chuyển chuỗi về chữ thường, bỏ dấu tiếng Việt (kể cả `đ` -> `d`) và dấu tổ hợp Unicode.
  static String normalize(String input) {
    if (input.isEmpty) return '';
    final lower = input.toLowerCase().replaceAll(_combiningMarks, '');
    final buffer = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buffer.write(_vietnameseMap[ch] ?? ch);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Kiểm tra bản ghi khớp từ khóa theo tên cuộc họp, tên tệp hoặc ngày/giờ ghi hình.
  static bool matches(RecordingModel item, String rawQuery) {
    final normalizedQuery = normalize(rawQuery);
    if (normalizedQuery.isEmpty) return true;

    final local = item.recordedAt.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString().padLeft(4, '0');
    final dateTokens = [
      '$dd/$mm/$yyyy',
      '${local.day}/${local.month}/$yyyy',
      '$dd-$mm-$yyyy',
      '$yyyy-$mm-$dd',
      '$yyyy$mm$dd',
      '$dd/$mm',
      item.formattedTime,
    ].join(' ');

    final haystack = [
      normalize(item.meetingName),
      normalize(item.fileName),
      if (item.meetingId != null) normalize(item.meetingId!),
      dateTokens,
    ].join(' ');

    final tokens = normalizedQuery.split(' ');
    for (final token in tokens) {
      if (token.isNotEmpty && !haystack.contains(token)) {
        return false;
      }
    }
    return true;
  }
}
