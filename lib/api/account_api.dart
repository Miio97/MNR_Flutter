import 'dart:convert';
import 'dart:typed_data';

import 'api_client.dart';
import 'api_exception.dart';

/// Kết quả gọi `POST /api/v1/avatar/get`.
final class AvatarFetchResult {
  final String version;
  final Uint8List? imageBytes;

  const AvatarFetchResult({required this.version, this.imageBytes});

  bool get hasAvatar => version.isNotEmpty;
  bool get unchanged => version.isNotEmpty && imageBytes == null;
}

/// Lấy ảnh đại diện người dùng qua HTTPS (`POST /api/v1/avatar/get`).
final class AccountApi {
  AccountApi({required this._api});

  final ApiClient _api;

  /// Tải ảnh đại diện của bản thân hoặc `targetUserId`, đối chiếu `knownVersion`.
  Future<AvatarFetchResult> getAvatar({
    int? targetUserId,
    String? knownVersion,
  }) async {
    final headers = <String, String>{
      if (targetUserId != null && targetUserId > 0)
        'X-Avatar-Target': '$targetUserId',
      if (knownVersion != null && knownVersion.isNotEmpty)
        'X-Avatar-Version': knownVersion,
    };

    final data = await _api.uploadBytes(
      'avatar/get',
      const <int>[],
      headers: headers,
    );

    try {
      final version = data['version'] as String? ?? '';
      final rawImage = data['image'] as String?;
      Uint8List? bytes;
      if (rawImage != null && rawImage.isNotEmpty) {
        bytes = base64Decode(rawImage);
      }
      return AvatarFetchResult(version: version, imageBytes: bytes);
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
