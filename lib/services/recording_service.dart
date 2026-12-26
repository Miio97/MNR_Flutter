import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../model/recording.dart';

/// Mã lỗi nghiệp vụ của tính năng Bản ghi cục bộ.
enum RecordingErrorCode {
  unauthenticated,
  unauthorizedAccount,
  storageReadFailed,
  storageWriteFailed,
  fileMissing,
  invalidFormat,
  corruptedVideo,
  externalDeleteForbidden,
  unsafePath,
  trashFailed,
  shareFailed,
  pickerFailed,
}

/// Ngoại lệ có mã rõ ràng cho các thao tác quản lý bản ghi.
final class RecordingException implements Exception {
  const RecordingException(this.code, this.message);

  final RecordingErrorCode code;
  final String message;

  @override
  String toString() => 'RecordingException(${code.name}: $message)';
}

/// Kết quả chia sẻ bản ghi qua giao diện hệ thống.
enum RecordingShareOutcome {
  /// Hệ điều hành xác nhận người dùng đã chọn đích chia sẻ thành công.
  shared,

  /// Người dùng đóng/hủy bảng chia sẻ.
  dismissed,

  /// Đã gọi bảng chia sẻ nhưng nền tảng không cung cấp xác nhận hoàn tất.
  unavailable,
}

/// Kết quả trích xuất thông tin kỹ thuật và ảnh thu nhỏ từ tệp video.
final class RecordingProbeData {
  const RecordingProbeData({
    this.duration = Duration.zero,
    this.width,
    this.height,
    this.thumbnailPath,
    this.isCorrupted = false,
  });

  final Duration duration;
  final int? width;
  final int? height;
  final String? thumbnailPath;
  final bool isCorrupted;
}

/// Giao diện trích xuất metadata & thumbnail từ video thật (cho phép thay thế khi test).
abstract interface class RecordingMediaProbe {
  Future<RecordingProbeData> probe({
    required String videoPath,
    String? thumbnailOutputPath,
  });
}

/// Trích xuất metadata và thumbnail qua MethodChannel native Android/iOS.
final class PlatformRecordingMediaProbe implements RecordingMediaProbe {
  const PlatformRecordingMediaProbe();

  static const MethodChannel _channel = MethodChannel('mmr/recording_media');

  @override
  Future<RecordingProbeData> probe({
    required String videoPath,
    String? thumbnailOutputPath,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'probeAndThumbnail',
        <String, dynamic>{
          'videoPath': videoPath,
          'thumbnailPath': thumbnailOutputPath,
          'maxWidth': 480,
        },
      );
      if (result == null) {
        return const RecordingProbeData();
      }
      final durationMs = (result['durationMs'] as num?)?.toInt() ?? 0;
      final width = (result['width'] as num?)?.toInt();
      final height = (result['height'] as num?)?.toInt();
      final thumb = result['thumbnailPath'] as String?;
      return RecordingProbeData(
        duration: durationMs > 0
            ? Duration(milliseconds: durationMs)
            : Duration.zero,
        width: (width != null && width > 0) ? width : null,
        height: (height != null && height > 0) ? height : null,
        thumbnailPath: (thumb != null && thumb.isNotEmpty) ? thumb : null,
      );
    } on MissingPluginException {
      return const RecordingProbeData();
    } on PlatformException catch (e) {
      if (e.code == 'INVALID_VIDEO') {
        return const RecordingProbeData(isCorrupted: true);
      }
      if (e.code == 'FILE_MISSING') {
        throw const RecordingException(
          RecordingErrorCode.fileMissing,
          'File đã bị di chuyển hoặc không còn tồn tại.',
        );
      }
      return const RecordingProbeData();
    }
  }
}

/// Thông tin tệp được người dùng chọn từ trình chọn tệp hệ thống.
final class PickedVideoFile {
  const PickedVideoFile({required this.path, required this.name});

  final String path;
  final String name;
}

/// Giao diện mở trình chọn video hệ thống.
abstract interface class RecordingFilePicker {
  Future<PickedVideoFile?> pickMp4Video();
}

final class SystemRecordingFilePicker implements RecordingFilePicker {
  const SystemRecordingFilePicker();

  @override
  Future<PickedVideoFile?> pickMp4Video() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Chọn video MP4',
      type: FileType.custom,
      allowedExtensions: const ['mp4'],
    );
    final path = picked?.path;
    if (picked == null || path == null || path.trim().isEmpty) {
      return null;
    }
    return PickedVideoFile(
      path: path,
      name: picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : p.basename(path),
    );
  }
}

/// Giao diện gọi chia sẻ tệp qua hệ điều hành.
abstract interface class RecordingShareHandler {
  Future<RecordingShareOutcome> shareVideo({
    required RecordingModel recording,
    Rect? sharePositionOrigin,
  });
}

final class SystemRecordingShareHandler implements RecordingShareHandler {
  const SystemRecordingShareHandler();

  @override
  Future<RecordingShareOutcome> shareVideo({
    required RecordingModel recording,
    Rect? sharePositionOrigin,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            recording.filePath,
            mimeType: 'video/mp4',
            name: recording.fileName,
          ),
        ],
        title: recording.meetingName,
        subject: recording.meetingName,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => RecordingShareOutcome.shared,
      ShareResultStatus.dismissed => RecordingShareOutcome.dismissed,
      ShareResultStatus.unavailable => RecordingShareOutcome.unavailable,
    };
  }
}

/// Hàm di chuyển tệp vào thùng rác an toàn của ứng dụng (cho phép giả lập lỗi khi test).
typedef TrashFileMover = Future<void> Function(
  File sourceFile,
  File destinationTrashFile,
);

/// Chỉ tệp tạm này được gửi tới bộ mã hoá. Tài khoản được chốt lúc bắt đầu,
/// kể cả khi người dùng đăng xuất trong lúc Android hoàn tất MP4.
final class RecordingDraft {
  RecordingDraft._(
    this._service,
    this._file,
    this._ownerId,
    this._meetingName,
    this._meetingId,
    this._recordedAt,
  );

  final RecordingService _service;
  final File _file;
  final int _ownerId;
  final String _meetingName, _meetingId;
  final DateTime _recordedAt;
  Future<RecordingModel>? _completion;
  bool _discarded = false;

  String get path => _file.path;

  /// Chỉ gọi sau khi bộ mã hoá đã đóng MP4. Hai tín hiệu dừng dùng cùng kết quả.
  Future<RecordingModel> complete() async {
    if (_discarded) {
      throw const RecordingException(
        RecordingErrorCode.fileMissing,
        'Bản ghi đã bị hủy.',
      );
    }
    return _completion ??= _service._publishCapture(this);
  }

  Future<void> discard() async {
    if (_completion != null || _discarded) return;
    _discarded = true;
    await RecordingService._deleteTemporaryFile(_file);
  }
}

/// Quản lý lưu trữ cục bộ, đồng bộ metadata, chọn video, chia sẻ và xóa an toàn theo tài khoản.
final class RecordingService {
  RecordingService(
    AppConfig config, {
    Future<Directory> Function()? baseDirectoryProvider,
    RecordingMediaProbe? mediaProbe,
    RecordingFilePicker? filePicker,
    RecordingShareHandler? shareHandler,
    TrashFileMover? trashFileMover,
  }) : _originKey = _encodeOrigin(config.base.origin),
       _baseDirectoryProvider =
           baseDirectoryProvider ?? _defaultSupportDirectory,
       _mediaProbe = mediaProbe ?? const PlatformRecordingMediaProbe(),
       _filePicker = filePicker ?? const SystemRecordingFilePicker(),
       _shareHandler = shareHandler ?? const SystemRecordingShareHandler(),
       _trashFileMover = trashFileMover ?? _defaultTrashMove;

  final String _originKey;
  final Future<Directory> Function() _baseDirectoryProvider;
  final RecordingMediaProbe _mediaProbe;
  final RecordingFilePicker _filePicker;
  final RecordingShareHandler _shareHandler;
  final TrashFileMover _trashFileMover;

  final Set<String> _inProgressPaths = <String>{};
  final StreamController<int> _libraryChanges =
      StreamController<int>.broadcast();
  Future<void> _serialQueue = Future<void>.value();

  static Future<Directory> _defaultSupportDirectory() async {
    try {
      return await getApplicationSupportDirectory();
    } on MissingPluginException {
      return Directory.systemTemp;
    }
  }

  static const Set<String> _incompleteExtensions = {
    '.part',
    '.tmp',
    '.temp',
    '.recording',
    '.incomplete',
    '.writing',
  };

  static const Set<String> _validMp4BrandsAndBoxes = {
    'ftyp',
    'moov',
    'mdat',
    'free',
    'skip',
    'wide',
    'styp',
    'pnot',
  };

  /// Phát `userId` mỗi khi thư viện của tài khoản có thay đổi (đăng ký mới, xóa, khôi phục).
  Stream<int> get onLibraryChanged => _libraryChanges.stream;

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  void _requireValidUser(int userId) {
    if (userId <= 0) {
      throw const RecordingException(
        RecordingErrorCode.unauthenticated,
        'Vui lòng đăng nhập để truy cập thư viện bản ghi.',
      );
    }
  }

  /// Đánh dấu đường dẫn đang ghi hình dở để thư viện không quét nhầm.
  void markRecordingInProgress(String filePath) {
    _inProgressPaths.add(_normalizePath(filePath));
  }

  /// Bỏ đánh dấu đường dẫn đang ghi dở.
  void unmarkRecordingInProgress(String filePath) {
    _inProgressPaths.remove(_normalizePath(filePath));
  }

  /// Tên ẩn giúp cả lần quét sau khi khởi động lại bỏ qua video chưa đóng.
  Future<RecordingDraft> prepareCapture({
    required int userId,
    required String meetingName,
    required String meetingId,
    DateTime? recordedAt,
  }) async {
    _requireValidUser(userId);
    final start = (recordedAt ?? DateTime.now()).toUtc();
    try {
      final dir = await _videosDirectory(userId, create: true);
      final file = File(p.join(dir.path, '.capture_${newId()}.mp4'));
      await file.create(exclusive: true);
      return RecordingDraft._(
        this,
        file,
        userId,
        RecordingFileName.sanitizeMeetingName(meetingName),
        meetingId,
        start,
      );
    } on FileSystemException {
      throw const RecordingException(
        RecordingErrorCode.storageWriteFailed,
        'Không thể tạo tệp ghi hình. Hãy kiểm tra dung lượng trống.',
      );
    }
  }

  static Future<void> _deleteTemporaryFile(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Bộ mã hoá cũng có thể đã dọn tệp khi dừng không thành công.
    }
  }

  Future<RecordingModel> _publishCapture(RecordingDraft draft) =>
      _synchronized(() async {
        final userId = draft._ownerId;
        final file = draft._file;
        final id = 'rec_${newId()}';
        var published = false;
        try {
          if (await FileSystemEntity.type(file.path, followLinks: false) !=
              FileSystemEntityType.file) {
            throw const RecordingException(
              RecordingErrorCode.fileMissing,
              'Không tìm thấy tệp ghi hình.',
            );
          }
          final built = await _buildManagedModelFromDisk(
            userId: userId,
            id: id,
            file: file,
            fileSize: await file.length(),
            meetingName: draft._meetingName,
            meetingId: draft._meetingId,
            recordedAt: draft._recordedAt,
          );
          if (built.isCorrupted ||
              built.duration <= Duration.zero ||
              (built.width ?? 0) <= 0 ||
              (built.height ?? 0) <= 0) {
            throw const RecordingException(
              RecordingErrorCode.corruptedVideo,
              'Video chưa hoàn tất hoặc không có khung hình hợp lệ.',
            );
          }
          // Đổi tên trong cùng thư mục sau khi kiểm tra. Không sao chép cả
          // video lớn và không để trình phát đọc được một phần tệp.
          final destination = _resolveUniqueVideoFileSync(
            videosDir: file.parent,
            meetingName: built.meetingName,
            recordedAt: built.recordedAt,
          );
          await file.rename(destination.path);
          published = true;
          final saved = built.copyWith(
            filePath: destination.path,
            fileName: p.basename(destination.path),
          );
          final existing = _readMetadataEntriesSync(
            await _metadataFile(userId),
            expectedUserId: userId,
            allowRecoverIfVideoDirExists: true,
          );
          await _indexRecording(existing, saved);
          return saved;
        } on FileSystemException {
          throw RecordingException(
            RecordingErrorCode.storageWriteFailed,
            published
                ? 'Đã lưu video. Hãy tải lại thư viện để cập nhật bản ghi.'
                : 'Không thể lưu video. Hãy kiểm tra dung lượng trống.',
          );
        } finally {
          if (!published) {
            await _deleteTemporaryFile(file);
            await _deleteTemporaryFile(
              File(p.join(file.parent.parent.path, 'thumbnails', '$id.jpg')),
            );
          }
        }
      });

  /// Cấp trước đường dẫn đích theo quy ước `TenCuocHop_yyyyMMdd_HHmmss_SSS.mp4` không trùng tên.
  Future<File> allocateRecordingOutputFile({
    required int userId,
    required String meetingName,
    DateTime? recordedAt,
  }) async {
    _requireValidUser(userId);
    final videosDir = await _videosDirectory(userId, create: true);
    final timestamp = recordedAt ?? DateTime.now();
    return _resolveUniqueVideoFileSync(
      videosDir: videosDir,
      meetingName: meetingName,
      recordedAt: timestamp,
    );
  }

  Future<Directory> _accountDirectory(int userId, {bool create = false}) async {
    final base = await _baseDirectoryProvider();
    final dir = Directory(
      p.join(base.path, 'mmr_recordings', _originKey, 'u_$userId'),
    );
    if (create && !_safeDirExistsSync(dir)) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> _videosDirectory(int userId, {bool create = false}) async {
    final accountDir = await _accountDirectory(userId, create: create);
    final dir = Directory(p.join(accountDir.path, 'videos'));
    if (create && !_safeDirExistsSync(dir)) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> _thumbnailsDirectory(
    int userId, {
    bool create = false,
  }) async {
    final accountDir = await _accountDirectory(userId, create: create);
    final dir = Directory(p.join(accountDir.path, 'thumbnails'));
    if (create && !_safeDirExistsSync(dir)) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> _sessionThumbnailsDirectory(
    int userId, {
    bool create = false,
  }) async {
    final accountDir = await _accountDirectory(userId, create: create);
    final dir = Directory(p.join(accountDir.path, 'session_thumbnails'));
    if (create && !_safeDirExistsSync(dir)) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> _trashDirectory(int userId, {bool create = false}) async {
    final accountDir = await _accountDirectory(userId, create: create);
    final dir = Directory(p.join(accountDir.path, 'trash'));
    if (create && !_safeDirExistsSync(dir)) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<File> _metadataFile(int userId, {bool createDir = false}) async {
    final accountDir = await _accountDirectory(userId, create: createDir);
    return File(p.join(accountDir.path, 'metadata.json'));
  }

  Future<File> _trashIndexFile(int userId, {bool createDir = false}) async {
    final trashDir = await _trashDirectory(userId, create: createDir);
    return File(p.join(trashDir.path, 'trash_index.json'));
  }

  /// Tải và đồng bộ danh sách bản ghi do ứng dụng quản lý của `userId`.
  Future<List<RecordingModel>> loadRecordings(int userId) {
    _requireValidUser(userId);
    return _synchronized(() => _loadAndSyncInternal(userId));
  }

  Future<List<RecordingModel>> _loadAndSyncInternal(int userId) async {
    final Directory accountDir;
    final Directory videosDir;
    try {
      accountDir = await _accountDirectory(userId, create: false);
      videosDir = Directory(p.join(accountDir.path, 'videos'));
    } catch (_) {
      throw const RecordingException(
        RecordingErrorCode.storageReadFailed,
        'Không thể truy cập thư mục lưu trữ bản ghi.',
      );
    }

    final metaFile = File(p.join(accountDir.path, 'metadata.json'));
    final metaExists = _safeFileExistsSync(metaFile);
    final videosDirExists = _safeDirExistsSync(videosDir);
    if (!metaExists && !videosDirExists) {
      return const <RecordingModel>[];
    }

    final rawIndexed = _readMetadataEntriesSync(
      metaFile,
      expectedUserId: userId,
      allowRecoverIfVideoDirExists: videosDirExists,
    );

    final byNormalizedPath = <String, RecordingModel>{};
    final usedIds = <String>{};
    var metadataDirty = false;

    for (final item in rawIndexed) {
      if (item.ownerId != userId || !item.isManaged) {
        metadataDirty = true;
        continue;
      }
      if (!_isWithinDirectory(videosDir.path, item.filePath)) {
        metadataDirty = true;
        continue;
      }
      final normPath = _normalizePath(item.filePath);
      if (_isIncompleteFile(item.filePath) ||
          _inProgressPaths.contains(normPath)) {
        continue;
      }
      if (byNormalizedPath.containsKey(normPath) || usedIds.contains(item.id)) {
        metadataDirty = true;
        continue;
      }

      final synced = await _syncManagedEntry(userId, item);
      if (_hasMeaningfulMetadataDiff(item, synced)) {
        metadataDirty = true;
      }
      byNormalizedPath[normPath] = synced;
      usedIds.add(synced.id);
    }

    if (videosDirExists) {
      final List<FileSystemEntity> entities;
      try {
        entities = videosDir.listSync(followLinks: false);
      } catch (_) {
        throw const RecordingException(
          RecordingErrorCode.storageReadFailed,
          'Không thể đọc danh sách tệp bản ghi trên thiết bị.',
        );
      }

      for (final entity in entities) {
        if (entity is! File) continue;
        final filePath = entity.path;
        final normPath = _normalizePath(filePath);
        if (byNormalizedPath.containsKey(normPath)) continue;
        if (_isIncompleteFile(filePath) ||
            _inProgressPaths.contains(normPath)) {
          continue;
        }
        if (p.extension(filePath).toLowerCase() != '.mp4') continue;

        final FileStat stat;
        try {
          stat = entity.statSync();
        } catch (_) {
          continue;
        }
        if (stat.size <= 0) continue;

        final fileName = p.basename(filePath);
        final parsed = RecordingFileName.parse(
          fileName,
          fallbackTime: stat.modified,
        );
        final id = _deterministicIdForPath(userId, fileName);
        final recordId = usedIds.contains(id) ? 'rec_${newId()}' : id;
        final discovered = await _buildManagedModelFromDisk(
          userId: userId,
          id: recordId,
          file: entity,
          fileSize: stat.size,
          meetingName: parsed.meetingName,
          recordedAt: parsed.recordedAt ?? stat.modified.toUtc(),
        );
        byNormalizedPath[normPath] = discovered;
        usedIds.add(discovered.id);
        metadataDirty = true;
      }
    }

    final result = byNormalizedPath.values.toList()..sort(_compareNewestFirst);
    if (metadataDirty) {
      await _writeMetadataEntries(userId, result);
    }
    return List<RecordingModel>.unmodifiable(result);
  }

  Future<RecordingModel> _syncManagedEntry(
    int userId,
    RecordingModel item,
  ) async {
    final file = File(item.filePath);
    if (!_safeFileExistsSync(file)) {
      return item.copyWith(isMissing: true);
    }
    final FileStat stat;
    try {
      stat = file.statSync();
    } catch (_) {
      return item.copyWith(isMissing: true);
    }

    final validHeader = _looksLikeValidMp4Sync(file);
    if (!validHeader) {
      return item.copyWith(
        fileSize: stat.size,
        isMissing: false,
        isCorrupted: true,
      );
    }

    var thumbPath = item.thumbnailPath;
    if (thumbPath != null && !_safeFileExistsSync(File(thumbPath))) {
      thumbPath = null;
    }

    var duration = item.duration;
    var width = item.width;
    var height = item.height;
    var isCorrupted = false;

    if (thumbPath == null || duration <= Duration.zero) {
      final thumbsDir = await _thumbnailsDirectory(userId, create: true);
      final expectedThumb = p.join(thumbsDir.path, '${item.id}.jpg');
      final probed = await _mediaProbe.probe(
        videoPath: file.path,
        thumbnailOutputPath: thumbPath ?? expectedThumb,
      );
      isCorrupted = probed.isCorrupted;
      if (!isCorrupted) {
        if (probed.duration > Duration.zero) {
          duration = probed.duration;
        }
        width = probed.width ?? width;
        height = probed.height ?? height;
        if (probed.thumbnailPath != null &&
            _safeFileExistsSync(File(probed.thumbnailPath!))) {
          thumbPath = probed.thumbnailPath;
        }
      }
    }

    return item.copyWith(
      fileSize: stat.size,
      duration: duration,
      width: width,
      height: height,
      thumbnailPath: thumbPath,
      clearThumbnail: thumbPath == null,
      isMissing: false,
      isCorrupted: isCorrupted,
    );
  }

  /// Đăng ký một tệp bản ghi đã hoàn tất vào thư viện của `userId`.
  Future<RecordingModel> registerCompletedRecording({
    required int userId,
    required String sourceFilePath,
    required String meetingName,
    String? meetingId,
    DateTime? recordedAt,
    Duration? duration,
    bool deleteSourceAfterCopy = false,
  }) {
    _requireValidUser(userId);
    return _synchronized(() async {
      unmarkRecordingInProgress(sourceFilePath);
      if (_isIncompleteFile(sourceFilePath)) {
        throw const RecordingException(
          RecordingErrorCode.invalidFormat,
          'Không thể đăng ký tệp đang ghi dở vào thư viện.',
        );
      }
      if (p.extension(sourceFilePath).toLowerCase() != '.mp4') {
        throw const RecordingException(
          RecordingErrorCode.invalidFormat,
          'Bản ghi phải có định dạng MP4.',
        );
      }

      final sourceFile = File(sourceFilePath);
      if (!_safeFileExistsSync(sourceFile)) {
        throw const RecordingException(
          RecordingErrorCode.fileMissing,
          'Không tìm thấy tệp video đã ghi để lưu vào thư viện.',
        );
      }
      final sourceStat = sourceFile.statSync();
      if (sourceStat.size <= 0) {
        throw const RecordingException(
          RecordingErrorCode.corruptedVideo,
          'Tệp bản ghi trống hoặc chưa hoàn tất.',
        );
      }

      final videosDir = await _videosDirectory(userId, create: true);
      final metaFile = await _metadataFile(userId, createDir: true);
      final existing = _readMetadataEntriesSync(
        metaFile,
        expectedUserId: userId,
        allowRecoverIfVideoDirExists: true,
      );

      final timestamp = (recordedAt ?? DateTime.now()).toUtc();
      final cleanedTitle = RecordingFileName.sanitizeMeetingName(meetingName);
      final File managedFile;
      final isAlreadyInVideos = _isWithinDirectory(
        videosDir.path,
        sourceFile.path,
      );

      if (isAlreadyInVideos) {
        managedFile = sourceFile;
      } else {
        managedFile = _resolveUniqueVideoFileSync(
          videosDir: videosDir,
          meetingName: cleanedTitle,
          recordedAt: timestamp,
        );
        final stagingFile = File('${managedFile.path}.tmp');
        try {
          sourceFile.copySync(stagingFile.path);
          stagingFile.renameSync(managedFile.path);
          if (deleteSourceAfterCopy && _safeFileExistsSync(sourceFile)) {
            sourceFile.deleteSync();
          }
        } catch (_) {
          if (_safeFileExistsSync(stagingFile)) {
            try {
              stagingFile.deleteSync();
            } catch (_) {}
          }
          throw const RecordingException(
            RecordingErrorCode.storageWriteFailed,
            'Không thể lưu tệp bản ghi vào thư mục ứng dụng.',
          );
        }
      }

      final normManagedPath = _normalizePath(managedFile.path);
      final duplicateIndex = existing.indexWhere(
        (e) => _normalizePath(e.filePath) == normManagedPath,
      );

      final managedStat = managedFile.statSync();
      final recordId = duplicateIndex >= 0
          ? existing[duplicateIndex].id
          : 'rec_${newId()}';

      final built = await _buildManagedModelFromDisk(
        userId: userId,
        id: recordId,
        file: managedFile,
        fileSize: managedStat.size,
        meetingId:
            meetingId ??
            (duplicateIndex >= 0 ? existing[duplicateIndex].meetingId : null),
        meetingName: cleanedTitle,
        recordedAt: recordedAt != null
            ? timestamp
            : (duplicateIndex >= 0
                  ? existing[duplicateIndex].recordedAt
                  : timestamp),
        knownDuration: duration,
      );

      await _indexRecording(existing, built);
      return built;
    });
  }

  Future<void> _indexRecording(
    List<RecordingModel> existing,
    RecordingModel built,
  ) async {
    final path = _normalizePath(built.filePath);
    final updated = <RecordingModel>[
      for (final item in existing)
        if (_normalizePath(item.filePath) != path) item,
      built,
    ]..sort(_compareNewestFirst);
    await _writeMetadataEntries(built.ownerId, updated);
    if (!_libraryChanges.isClosed) _libraryChanges.add(built.ownerId);
  }

  Future<RecordingModel> _buildManagedModelFromDisk({
    required int userId,
    required String id,
    required File file,
    required int fileSize,
    required String meetingName,
    required DateTime recordedAt,
    String? meetingId,
    Duration? knownDuration,
  }) async {
    final validMp4 = _looksLikeValidMp4Sync(file);
    var duration = knownDuration ?? Duration.zero;
    int? width;
    int? height;
    String? thumbnailPath;
    var isCorrupted = !validMp4;

    if (validMp4) {
      final thumbsDir = await _thumbnailsDirectory(userId, create: true);
      final thumbTarget = p.join(thumbsDir.path, '$id.jpg');
      final probed = await _mediaProbe.probe(
        videoPath: file.path,
        thumbnailOutputPath: thumbTarget,
      );
      if (probed.isCorrupted) {
        isCorrupted = true;
      } else {
        if (probed.duration > Duration.zero) {
          duration = probed.duration;
        }
        width = probed.width;
        height = probed.height;
        if (probed.thumbnailPath != null &&
            _safeFileExistsSync(File(probed.thumbnailPath!))) {
          thumbnailPath = probed.thumbnailPath;
        }
      }
    }

    return RecordingModel(
      id: id,
      meetingId: meetingId,
      meetingName: meetingName,
      fileName: p.basename(file.path),
      filePath: file.path,
      thumbnailPath: thumbnailPath,
      recordedAt: recordedAt.toUtc(),
      duration: duration,
      fileSize: fileSize,
      ownerId: userId,
      source: RecordingSource.managed,
      width: width,
      height: height,
      isMissing: false,
      isCorrupted: isCorrupted,
    );
  }

  /// Mở trình chọn tệp hệ thống để chọn video MP4 bên ngoài cho phiên hiện tại.
  Future<RecordingModel?> pickExternalVideo({required int userId}) async {
    if (userId < 0) {
      throw const RecordingException(
        RecordingErrorCode.unauthenticated,
        'Phiên người dùng không hợp lệ.',
      );
    }
    final PickedVideoFile? picked;
    try {
      picked = await _filePicker.pickMp4Video();
    } catch (_) {
      throw const RecordingException(
        RecordingErrorCode.pickerFailed,
        'Không thể mở trình chọn video trên thiết bị.',
      );
    }
    if (picked == null) return null;

    if (p.extension(picked.name).toLowerCase() != '.mp4' &&
        p.extension(picked.path).toLowerCase() != '.mp4') {
      throw const RecordingException(
        RecordingErrorCode.invalidFormat,
        'Vui lòng chọn tệp video định dạng MP4.',
      );
    }

    final file = File(picked.path);
    if (!_safeFileExistsSync(file)) {
      throw const RecordingException(
        RecordingErrorCode.fileMissing,
        'File đã bị di chuyển hoặc không còn tồn tại.',
      );
    }

    final FileStat stat;
    try {
      stat = file.statSync();
    } catch (_) {
      throw const RecordingException(
        RecordingErrorCode.storageReadFailed,
        'Không thể đọc thông tin tệp video đã chọn.',
      );
    }

    final parsed = RecordingFileName.parse(
      picked.name,
      fallbackTime: stat.modified,
    );
    final pathDigest = sha1
        .convert(utf8.encode(_normalizePath(file.path)))
        .toString()
        .substring(0, 16);
    final extId = 'ext_$pathDigest';

    final validMp4 = stat.size > 0 && _looksLikeValidMp4Sync(file);
    var duration = Duration.zero;
    int? width;
    int? height;
    String? thumbnailPath;
    var isCorrupted = !validMp4;

    if (validMp4) {
      try {
        final sessionThumbs = await _sessionThumbnailsDirectory(
          userId,
          create: true,
        );
        final thumbTarget = p.join(sessionThumbs.path, '$extId.jpg');
        final probed = await _mediaProbe.probe(
          videoPath: file.path,
          thumbnailOutputPath: thumbTarget,
        );
        if (probed.isCorrupted) {
          isCorrupted = true;
        } else {
          duration = probed.duration;
          width = probed.width;
          height = probed.height;
          if (probed.thumbnailPath != null &&
              _safeFileExistsSync(File(probed.thumbnailPath!))) {
            thumbnailPath = probed.thumbnailPath;
          }
        }
      } catch (_) {}
    }

    return RecordingModel(
      id: extId,
      meetingName: parsed.meetingName,
      fileName: picked.name,
      filePath: file.path,
      thumbnailPath: thumbnailPath,
      recordedAt: (parsed.recordedAt ?? stat.modified).toUtc(),
      duration: duration,
      fileSize: stat.size,
      ownerId: userId,
      source: RecordingSource.external,
      width: width,
      height: height,
      isMissing: false,
      isCorrupted: isCorrupted,
    );
  }

  /// Kiểm tra sự tồn tại thực tế của tệp bản ghi trước khi phát, xem chi tiết hoặc chia sẻ.
  Future<RecordingModel> verifyRecordingFile(RecordingModel item) async {
    final file = File(item.filePath);
    if (!_safeFileExistsSync(file)) {
      return item.copyWith(isMissing: true);
    }
    try {
      final stat = file.statSync();
      if (stat.size <= 0 || !_looksLikeValidMp4Sync(file)) {
        return item.copyWith(
          fileSize: stat.size,
          isMissing: false,
          isCorrupted: true,
        );
      }
      return item.copyWith(fileSize: stat.size, isMissing: false);
    } catch (_) {
      return item.copyWith(isMissing: true);
    }
  }

  /// Cập nhật thời lượng/kích thước khung hình thực tế hoặc đánh dấu lỗi nếu video hỏng.
  Future<RecordingModel> updatePlaybackMetadata({
    required int userId,
    required RecordingModel item,
    Duration? duration,
    int? width,
    int? height,
    bool? isCorrupted,
  }) {
    final updatedItem = item.copyWith(
      duration: (duration != null && duration > Duration.zero)
          ? duration
          : item.duration,
      width: (width != null && width > 0) ? width : item.width,
      height: (height != null && height > 0) ? height : item.height,
      isCorrupted: isCorrupted ?? item.isCorrupted,
    );
    if (!item.isManaged || userId <= 0 || item.ownerId != userId) {
      return Future<RecordingModel>.value(updatedItem);
    }
    return _synchronized(() async {
      try {
        final metaFile = await _metadataFile(userId, createDir: false);
        if (!_safeFileExistsSync(metaFile)) return updatedItem;
        final entries = _readMetadataEntriesSync(
          metaFile,
          expectedUserId: userId,
          allowRecoverIfVideoDirExists: true,
        );
        final idx = entries.indexWhere((e) => e.id == item.id);
        if (idx < 0) return updatedItem;
        final next = List<RecordingModel>.of(entries);
        next[idx] = updatedItem;
        await _writeMetadataEntries(userId, next);
      } catch (_) {}
      return updatedItem;
    });
  }

  /// Chia sẻ tệp video thực tế qua giao diện hệ thống Android/iOS.
  Future<RecordingShareOutcome> shareRecording(
    RecordingModel recording, {
    Rect? sharePositionOrigin,
  }) async {
    final verified = await verifyRecordingFile(recording);
    if (verified.isMissing) {
      throw const RecordingException(
        RecordingErrorCode.fileMissing,
        'File đã bị di chuyển hoặc không còn tồn tại.',
      );
    }
    try {
      return await _shareHandler.shareVideo(
        recording: verified,
        sharePositionOrigin: sharePositionOrigin,
      );
    } on RecordingException {
      rethrow;
    } catch (_) {
      throw const RecordingException(
        RecordingErrorCode.shareFailed,
        'Không thể mở giao diện chia sẻ cho bản ghi này.',
      );
    }
  }

  /// Xóa bản ghi an toàn bằng cách chuyển vào thùng rác riêng của tài khoản (`trash/`).
  Future<void> deleteRecording({
    required int userId,
    required RecordingModel recording,
  }) {
    _requireValidUser(userId);
    if (!recording.isManaged) {
      throw const RecordingException(
        RecordingErrorCode.externalDeleteForbidden,
        'Không thể xóa tệp video gốc được mở từ bên ngoài thư viện.',
      );
    }
    if (recording.ownerId != userId) {
      throw const RecordingException(
        RecordingErrorCode.unauthorizedAccount,
        'Bạn không có quyền xóa bản ghi của tài khoản khác.',
      );
    }

    return _synchronized(() async {
      final videosDir = await _videosDirectory(userId, create: false);
      if (!_isWithinDirectory(videosDir.path, recording.filePath)) {
        throw const RecordingException(
          RecordingErrorCode.unsafePath,
          'Đường dẫn bản ghi nằm ngoài phạm vi thư viện ứng dụng.',
        );
      }

      final videoFile = File(recording.filePath);
      if (!_safeFileExistsSync(videoFile)) {
        throw const RecordingException(
          RecordingErrorCode.fileMissing,
          'File đã bị di chuyển hoặc không còn tồn tại.',
        );
      }

      final trashDir = await _trashDirectory(userId, create: true);
      final safeTrashVideoName =
          '${recording.id}_${p.basename(videoFile.path)}';
      final trashedVideoFile = File(p.join(trashDir.path, safeTrashVideoName));

      try {
        await _trashFileMover(videoFile, trashedVideoFile);
      } catch (_) {
        throw const RecordingException(
          RecordingErrorCode.trashFailed,
          'Không thể chuyển bản ghi vào thùng rác an toàn. Dữ liệu vẫn được giữ nguyên.',
        );
      }

      String? trashedThumbPath;
      final thumbPath = recording.thumbnailPath;
      if (thumbPath != null && thumbPath.isNotEmpty) {
        final thumbsDir = await _thumbnailsDirectory(userId, create: false);
        if (_isWithinDirectory(thumbsDir.path, thumbPath)) {
          final thumbFile = File(thumbPath);
          if (_safeFileExistsSync(thumbFile)) {
            final destThumb = File(
              p.join(trashDir.path, '${recording.id}.jpg'),
            );
            try {
              _moveFileSync(thumbFile, destThumb);
              trashedThumbPath = destThumb.path;
            } catch (_) {}
          }
        }
      }

      try {
        final metaFile = await _metadataFile(userId, createDir: true);
        final entries = _readMetadataEntriesSync(
          metaFile,
          expectedUserId: userId,
          allowRecoverIfVideoDirExists: true,
        );
        final remaining = entries
            .where(
              (e) =>
                  e.id != recording.id &&
                  _normalizePath(e.filePath) !=
                      _normalizePath(recording.filePath),
            )
            .toList();
        await _writeMetadataEntries(userId, remaining);
        await _recordTrashedEntry(
          userId: userId,
          original: recording,
          trashedVideoPath: trashedVideoFile.path,
          trashedThumbnailPath: trashedThumbPath,
        );
      } catch (_) {
        try {
          if (_safeFileExistsSync(trashedVideoFile) &&
              !_safeFileExistsSync(videoFile)) {
            _moveFileSync(trashedVideoFile, videoFile);
          }
        } catch (_) {}
        throw const RecordingException(
          RecordingErrorCode.storageWriteFailed,
          'Không thể cập nhật dữ liệu thư viện sau khi xóa.',
        );
      }

      if (!_libraryChanges.isClosed) {
        _libraryChanges.add(userId);
      }
    });
  }

  /// Khôi phục bản ghi vừa chuyển vào thùng rác của tài khoản `userId`.
  Future<RecordingModel?> restoreDeletedRecording({
    required int userId,
    required String recordingId,
  }) {
    _requireValidUser(userId);
    return _synchronized(() async {
      final indexFile = await _trashIndexFile(userId, createDir: false);
      if (!_safeFileExistsSync(indexFile)) return null;

      final List<Map<String, dynamic>> rawItems;
      try {
        final decoded =
            jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
        rawItems = (decoded['items'] as List? ?? const [])
            .cast<Map<String, dynamic>>()
            .toList();
      } catch (_) {
        return null;
      }

      final matchIdx = rawItems.indexWhere((e) => e['id'] == recordingId);
      if (matchIdx < 0) return null;

      final entry = rawItems[matchIdx];
      final trashedVideoPath = entry['trashedVideoPath'] as String?;
      final originalJson = entry['recording'] as Map<String, dynamic>?;
      if (trashedVideoPath == null || originalJson == null) return null;

      final trashedFile = File(trashedVideoPath);
      if (!_safeFileExistsSync(trashedFile)) return null;

      final original = RecordingModel.fromJson(originalJson);
      if (original.ownerId != userId) return null;

      final videosDir = await _videosDirectory(userId, create: true);
      var restoreTarget = File(original.filePath);
      if (!_isWithinDirectory(videosDir.path, restoreTarget.path) ||
          _safeFileExistsSync(restoreTarget)) {
        restoreTarget = _resolveUniqueVideoFileSync(
          videosDir: videosDir,
          meetingName: original.meetingName,
          recordedAt: original.recordedAt,
        );
      }

      _moveFileSync(trashedFile, restoreTarget);

      String? restoredThumbPath;
      final trashedThumbPath = entry['trashedThumbnailPath'] as String?;
      if (trashedThumbPath != null &&
          _safeFileExistsSync(File(trashedThumbPath))) {
        final thumbsDir = await _thumbnailsDirectory(userId, create: true);
        final destThumb = File(p.join(thumbsDir.path, '${original.id}.jpg'));
        try {
          _moveFileSync(File(trashedThumbPath), destThumb);
          restoredThumbPath = destThumb.path;
        } catch (_) {}
      }

      final restored = original.copyWith(
        fileName: p.basename(restoreTarget.path),
        filePath: restoreTarget.path,
        thumbnailPath: restoredThumbPath,
        clearThumbnail: restoredThumbPath == null,
        isMissing: false,
      );

      final metaFile = await _metadataFile(userId, createDir: true);
      final existing = _readMetadataEntriesSync(
        metaFile,
        expectedUserId: userId,
        allowRecoverIfVideoDirExists: true,
      );
      final merged = <RecordingModel>[
        for (final item in existing)
          if (item.id != restored.id) item,
        restored,
      ]..sort(_compareNewestFirst);
      await _writeMetadataEntries(userId, merged);

      rawItems.removeAt(matchIdx);
      _atomicWriteJsonSync(indexFile, {'version': 1, 'items': rawItems});

      if (!_libraryChanges.isClosed) {
        _libraryChanges.add(userId);
      }
      return restored;
    });
  }

  /// Dọn ảnh thu nhỏ tạm của các video mở từ bên ngoài khi kết thúc phiên.
  Future<void> clearSessionThumbnails(int userId) async {
    if (userId < 0) return;
    try {
      final dir = await _sessionThumbnailsDirectory(userId, create: false);
      if (_safeDirExistsSync(dir)) {
        dir.deleteSync(recursive: true);
      }
    } catch (_) {}
  }

  void dispose() {
    if (!_libraryChanges.isClosed) {
      unawaited(_libraryChanges.close());
    }
  }

  static List<RecordingModel> _readMetadataEntriesSync(
    File metaFile, {
    required int expectedUserId,
    required bool allowRecoverIfVideoDirExists,
  }) {
    if (!_safeFileExistsSync(metaFile)) {
      return const <RecordingModel>[];
    }
    try {
      final content = metaFile.readAsStringSync();
      if (content.trim().isEmpty) return const <RecordingModel>[];
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Root metadata must be an object');
      }
      final rawList = decoded['items'];
      if (rawList is! List) {
        throw const FormatException('Metadata items must be a list');
      }
      final items = <RecordingModel>[];
      for (final raw in rawList) {
        if (raw is! Map<String, dynamic>) continue;
        try {
          final parsed = RecordingModel.fromJson(raw);
          if (parsed.ownerId == expectedUserId && parsed.isManaged) {
            items.add(parsed);
          }
        } catch (_) {}
      }
      return items;
    } on FileSystemException {
      throw const RecordingException(
        RecordingErrorCode.storageReadFailed,
        'Không thể đọc dữ liệu thư viện bản ghi.',
      );
    } on FormatException {
      if (allowRecoverIfVideoDirExists) {
        return const <RecordingModel>[];
      }
      throw const RecordingException(
        RecordingErrorCode.storageReadFailed,
        'Dữ liệu chỉ mục bản ghi bị hỏng và không thể đọc.',
      );
    }
  }

  Future<void> _writeMetadataEntries(
    int userId,
    List<RecordingModel> entries,
  ) async {
    final metaFile = await _metadataFile(userId, createDir: true);
    _atomicWriteJsonSync(metaFile, {
      'version': 1,
      'ownerId': userId,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': [for (final item in entries) item.toJson()],
    });
  }

  Future<void> _recordTrashedEntry({
    required int userId,
    required RecordingModel original,
    required String trashedVideoPath,
    String? trashedThumbnailPath,
  }) async {
    final indexFile = await _trashIndexFile(userId, createDir: true);
    var items = <Map<String, dynamic>>[];
    if (_safeFileExistsSync(indexFile)) {
      try {
        final decoded =
            jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
        items = (decoded['items'] as List? ?? const [])
            .cast<Map<String, dynamic>>()
            .toList();
      } catch (_) {
        items = <Map<String, dynamic>>[];
      }
    }
    items.removeWhere((e) => e['id'] == original.id);
    items.add({
      'id': original.id,
      'trashedAt': DateTime.now().toUtc().toIso8601String(),
      'trashedVideoPath': trashedVideoPath,
      'trashedThumbnailPath': ?trashedThumbnailPath,
      'recording': original.toJson(),
    });
    _atomicWriteJsonSync(indexFile, {'version': 1, 'items': items});
  }

  static void _atomicWriteJsonSync(
    File targetFile,
    Map<String, dynamic> payload,
  ) {
    final parent = targetFile.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final tempFile = File('${targetFile.path}.tmp');
    tempFile.writeAsStringSync(jsonEncode(payload), flush: true);
    if (Platform.isWindows && targetFile.existsSync()) {
      targetFile.deleteSync();
    }
    tempFile.renameSync(targetFile.path);
  }

  static File _resolveUniqueVideoFileSync({
    required Directory videosDir,
    required String meetingName,
    required DateTime recordedAt,
  }) {
    for (var attempt = 0; attempt < 1000; attempt++) {
      final candidateName = RecordingFileName.build(
        meetingName: meetingName,
        recordedAt: recordedAt,
        collisionIndex: attempt,
      );
      final candidate = File(p.join(videosDir.path, candidateName));
      if (!_safeFileExistsSync(candidate)) {
        return candidate;
      }
    }
    final fallbackName =
        '${RecordingFileName.sanitizeMeetingName(meetingName)}_${newId()}.mp4';
    return File(p.join(videosDir.path, fallbackName));
  }

  static Future<void> _defaultTrashMove(File source, File destination) async {
    _moveFileSync(source, destination);
  }

  static void _moveFileSync(File source, File destination) {
    final parent = destination.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    if (destination.existsSync()) {
      destination.deleteSync();
    }
    try {
      source.renameSync(destination.path);
    } on FileSystemException {
      final tempDest = File('${destination.path}.tmp');
      source.copySync(tempDest.path);
      final srcLen = source.lengthSync();
      final dstLen = tempDest.lengthSync();
      if (srcLen != dstLen) {
        try {
          tempDest.deleteSync();
        } catch (_) {}
        throw const FileSystemException('Incomplete trash copy');
      }
      tempDest.renameSync(destination.path);
      source.deleteSync();
    }
  }

  static bool _looksLikeValidMp4Sync(File file) {
    RandomAccessFile? raf;
    try {
      final length = file.lengthSync();
      if (length < 16) return false;
      raf = file.openSync(mode: FileMode.read);
      final header = raf.readSync(32);
      if (header.length < 12) return false;
      final boxType = ascii.decode(header.sublist(4, 8), allowInvalid: true);
      if (_validMp4BrandsAndBoxes.contains(boxType)) {
        return true;
      }
      final firstSize =
          (header[0] << 24) | (header[1] << 16) | (header[2] << 8) | header[3];
      if (firstSize >= 8 && firstSize + 8 <= header.length) {
        final secondType = ascii.decode(
          header.sublist(firstSize + 4, firstSize + 8),
          allowInvalid: true,
        );
        return _validMp4BrandsAndBoxes.contains(secondType);
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      try {
        raf?.closeSync();
      } catch (_) {}
    }
  }

  static bool _isIncompleteFile(String filePath) {
    final name = p.basename(filePath);
    if (name.startsWith('.') || name.startsWith('~')) return true;
    final lower = name.toLowerCase();
    for (final ext in _incompleteExtensions) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  static bool _isWithinDirectory(String parentDir, String childPath) {
    final normParent = _normalizePath(parentDir);
    final normChild = _normalizePath(childPath);
    return p.isWithin(normParent, normChild);
  }

  static String _normalizePath(String rawPath) {
    final normalized = p.normalize(p.absolute(rawPath));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static String _deterministicIdForPath(int userId, String fileName) {
    final digest = sha1
        .convert(utf8.encode('$userId:$fileName'))
        .toString()
        .substring(0, 16);
    return 'rec_$digest';
  }

  static bool _hasMeaningfulMetadataDiff(RecordingModel a, RecordingModel b) =>
      a.fileSize != b.fileSize ||
      a.duration != b.duration ||
      a.thumbnailPath != b.thumbnailPath ||
      a.width != b.width ||
      a.height != b.height ||
      a.isMissing != b.isMissing ||
      a.isCorrupted != b.isCorrupted;

  static int _compareNewestFirst(RecordingModel a, RecordingModel b) {
    final byTime = b.recordedAt.compareTo(a.recordedAt);
    if (byTime != 0) return byTime;
    return b.fileName.compareTo(a.fileName);
  }

  static bool _safeFileExistsSync(File file) {
    try {
      return file.existsSync();
    } catch (_) {
      return false;
    }
  }

  static bool _safeDirExistsSync(Directory dir) {
    try {
      return dir.existsSync();
    } catch (_) {
      return false;
    }
  }

  static String _encodeOrigin(String value) {
    final encoded = base64Url.encode(utf8.encode(value)).replaceAll('=', '');
    return encoded.length > 64 ? encoded.substring(0, 64) : encoded;
  }
}
