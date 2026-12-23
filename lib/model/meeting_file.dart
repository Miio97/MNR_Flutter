/// Metadata công khai. roomId ở đây là mã số của phòng, khác roomId của WSS.
final class MeetingFile {
  final int id;
  final int roomId;
  final int userId;
  final String senderName;
  final String originalName;
  final String? mimeType;
  final int sizeBytes;
  final String? checksum;
  final DateTime createdAt;

  // FileCatalog có trường này. FILE_LIST qua HTTPS có thể chỉ trả FileMetadata.
  final String? transport;

  MeetingFile.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      roomId = json['roomId'] as int,
      userId = json['userId'] as int,
      senderName = json['senderName'] as String,
      originalName = json['originalName'] as String,
      mimeType = json['mimeType'] as String?,
      sizeBytes = json['sizeBytes'] as int,
      checksum = json['checksum'] as String?,
      createdAt = DateTime.parse(json['createdAt'] as String).toUtc(),
      transport = json['transport'] as String? {
    if (sizeBytes < 0) throw const FormatException('Invalid sizeBytes');
  }

  String get catalogKey => '${transport ?? "server"}:$id';

  Map<String, dynamic> toJson() => {
    'id': id,
    'roomId': roomId,
    'userId': userId,
    'senderName': senderName,
    'originalName': originalName,
    'mimeType': ?mimeType,
    'sizeBytes': sizeBytes,
    'checksum': ?checksum,
    'createdAt': createdAt.toIso8601String(),
    'transport': ?transport,
  };
}

/// Trang trả về khi theo dõi danh sách tệp. Chỉ dùng next cùng version tương ứng.
final class FilePage {
  final List<MeetingFile> files;
  final int? version;
  final int? next;
  final bool more;

  FilePage.fromJson(Map<String, dynamic> json)
    : files = _files(json['files']),
      version = json['version'] as int?,
      next = json['next'] as int?,
      more = json['more'] as bool? ?? false;
}

final class FileDelta {
  final int baseVersion;
  final int version;
  final List<MeetingFile> added;
  final List<String> removed;

  FileDelta.fromJson(Map<String, dynamic> json)
    : baseVersion = json['baseVersion'] as int,
      version = json['version'] as int,
      added = _files(json['added']),
      removed = List<String>.unmodifiable(json['removed'] as List);
}

List<MeetingFile> _files(Object? items) => List.unmodifiable(
  (items as List).cast<Map<String, dynamic>>().map(MeetingFile.fromJson),
);
