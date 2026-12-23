import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../config.dart';

/// Bản ghi ảnh đại diện đã lưu cục bộ kèm `version` đối chiếu với máy chủ.
final class CachedAvatar {
  final String version;
  final Uint8List bytes;

  const CachedAvatar({required this.version, required this.bytes});
}

/// Cache ảnh đại diện theo `origin` máy chủ và `userId` trên bộ nhớ máy bằng `dart:io`.
/// Nếu tệp cache bị thiếu hoặc hỏng, trả về `null` để controller tải lại không kèm `X-Avatar-Version`.
final class AvatarCacheService {
  AvatarCacheService(AppConfig config, {Directory? baseDirectory})
    : _originKey = _sanitize(config.base.origin),
      _baseDirectory = baseDirectory ?? Directory.systemTemp;

  final String _originKey;
  final Directory _baseDirectory;

  Directory get _cacheDir => Directory(
    '${_baseDirectory.path}${Platform.pathSeparator}mmr_avatar_cache${Platform.pathSeparator}$_originKey',
  );

  File _versionFile(int userId) =>
      File('${_cacheDir.path}${Platform.pathSeparator}u_$userId.ver');

  File _imageFile(int userId) =>
      File('${_cacheDir.path}${Platform.pathSeparator}u_$userId.img');

  Future<CachedAvatar?> read(int userId) async {
    try {
      final versionFile = _versionFile(userId);
      final imageFile = _imageFile(userId);
      if (!await versionFile.exists() || !await imageFile.exists()) {
        return null;
      }
      final version = (await versionFile.readAsString()).trim();
      final bytes = await imageFile.readAsBytes();
      if (version.isEmpty || bytes.isEmpty) {
        await clear(userId);
        return null;
      }
      return CachedAvatar(version: version, bytes: bytes);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int userId, String version, Uint8List bytes) async {
    if (version.isEmpty || bytes.isEmpty) return;
    try {
      final dir = _cacheDir;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      await _imageFile(userId).writeAsBytes(bytes, flush: true);
      await _versionFile(userId).writeAsString(version, flush: true);
    } catch (_) {
      // Lỗi ghi cache đĩa không chặn hiển thị ảnh trong bộ nhớ.
    }
  }

  Future<void> clear(int userId) async {
    for (final file in [_versionFile(userId), _imageFile(userId)]) {
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }

  static String _sanitize(String value) {
    final encoded = base64Url.encode(utf8.encode(value)).replaceAll('=', '');
    return encoded.length > 64 ? encoded.substring(0, 64) : encoded;
  }
}
