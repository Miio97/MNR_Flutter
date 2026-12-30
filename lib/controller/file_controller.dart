import 'dart:async';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/file_api.dart';
import '../api/signaling_client.dart';
import '../model/meeting_file.dart';
import '../services/file_service.dart';
import '../services/room_session_service.dart';
import '../services/session_service.dart';

/// Trạng thái một lượt tải tệp lên hoặc chia sẻ P2P của chính người dùng.
enum FileUploadPhase {
  queued,
  hashing,
  uploading,
  completed,
  failed,
  cancelled,
}

/// Trạng thái một lượt tải tệp xuống máy của người dùng.
enum FileDownloadPhase {
  idle,
  downloading,
  completed,
  failed,
}

/// Một tác vụ gửi tệp (MMRF HTTPS hoặc P2P DataChannel) hiển thị tiến trình %.
final class FileUploadTask {
  final String uuid;
  final String roomIdentity;
  final int databaseRoomId;
  final String localPath;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String? checksum;
  final int sentBytes;
  final FileUploadPhase phase;
  final String transport;
  final String? errorMessage;
  final bool resumable;

  const FileUploadTask({
    required this.uuid,
    required this.roomIdentity,
    required this.databaseRoomId,
    required this.localPath,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    this.checksum,
    this.sentBytes = 0,
    this.phase = FileUploadPhase.queued,
    this.transport = 'server',
    this.errorMessage,
    this.resumable = false,
  });

  double get progress =>
      sizeBytes <= 0 ? 0 : (sentBytes / sizeBytes).clamp(0.0, 1.0);

  bool get isActive =>
      phase == FileUploadPhase.queued ||
      phase == FileUploadPhase.hashing ||
      phase == FileUploadPhase.uploading;

  FileUploadTask copyWith({
    String? checksum,
    int? sentBytes,
    FileUploadPhase? phase,
    String? transport,
    String? errorMessage,
    bool clearError = false,
    bool? resumable,
  }) => FileUploadTask(
    uuid: uuid,
    roomIdentity: roomIdentity,
    databaseRoomId: databaseRoomId,
    localPath: localPath,
    fileName: fileName,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    checksum: checksum ?? this.checksum,
    sentBytes: sentBytes ?? this.sentBytes,
    phase: phase ?? this.phase,
    transport: transport ?? this.transport,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    resumable: resumable ?? this.resumable,
  );
}

/// Trạng thái tải về của một mục trong danh sách tệp phòng họp (`transport:id`).
final class FileDownloadState {
  final String catalogKey;
  final FileDownloadPhase phase;
  final int receivedBytes;
  final int totalBytes;
  final String? savedPath;
  final String? errorMessage;

  const FileDownloadState({
    required this.catalogKey,
    this.phase = FileDownloadPhase.idle,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.savedPath,
    this.errorMessage,
  });

  double get progress =>
      totalBytes <= 0 ? 0 : (receivedBytes / totalBytes).clamp(0.0, 1.0);
}

/// Điều phối toàn bộ danh mục tệp thời gian thực (`FILES_WATCH`, `FILES_DELTA`, `FILES_RESYNC`),
/// chọn tệp hệ điều hành, gửi tệp (tự chọn MMRF HTTPS hoặc P2P DataChannel theo cấu hình máy chủ),
/// tải tệp kèm xác minh SHA-256 và mở bảng Chia sẻ / Lưu tệp hệ điều hành.
final class FileController extends ChangeNotifier {
  FileController({
    this.roomSession,
    SessionService? session,
    FileApi? fileApi,
    FileService? fileService,
  }) : _session = session ?? roomSession?.session,
       _api =
           fileApi ??
           ((roomSession?.session ?? session) != null &&
                   (roomSession?.signal ?? session?.signal) != null
               ? FileApi(
                   api: (roomSession?.session ?? session)!.api,
                   signal: (roomSession?.signal ?? session?.signal)!,
                 )
               : null) {
    _service =
        fileService ?? (_api != null ? FileService(fileApi: _api) : null);
    roomSession?.addListener(_onRoomSessionChanged);
    _session?.addListener(_onAccountChanged);
    _syncActiveRoom();
  }

  static const int defaultMaxFileBytes = 536870912; // 512 MiB

  final RoomSessionService? roomSession;
  final SessionService? _session;
  final FileApi? _api;
  late final FileService? _service;

  final List<StreamSubscription<SignalEvent>> _subs = [];
  String? _boundRoomId;
  int? _boundDatabaseRoomId;
  int? _boundUserId;
  int _roomEpoch = 0;
  int? _catalogVersion;
  bool _syncingCatalog = false;
  bool _loadingCatalog = false;
  String? _catalogError;

  // Cấu hình khả năng truyền tệp của máy chủ hiện tại
  bool _serverFilesEnabled = true;
  bool _rtcFilesEnabled = true;
  int _maxFileBytes = defaultMaxFileBytes;
  int _maxStoredBytes = 0;
  bool _configLoaded = false;
  List<dynamic> _iceServers = const [];

  final Map<String, MeetingFile> _filesByKey = {};
  final List<FileUploadTask> _uploads = [];
  final Map<String, FileCancelToken> _uploadCancelTokens = {};
  final Map<String, FileDownloadState> _downloadsByKey = {};
  final Map<String, FileCancelToken> _downloadCancelTokens = {};

  bool _pickingFiles = false;
  bool _processingUploadQueue = false;
  bool _panelOpen = false;
  int _unreadCount = 0;
  bool _wasReconnecting = false;
  bool _disposed = false;

  bool get isConnectedRoom =>
      _api != null &&
      _service != null &&
      roomSession != null &&
      roomSession!.inRoom &&
      _boundRoomId != null;

  int? get currentUserId => _session?.user?.id;
  bool get loadingCatalog => _loadingCatalog;
  String? get catalogError => _catalogError;
  bool get pickingFiles => _pickingFiles;
  bool get panelOpen => _panelOpen;
  int get unreadCount => _unreadCount;
  bool get hasUnread => _unreadCount > 0;

  /// Danh sách tệp trong phòng sắp từ mới nhất đến cũ nhất.
  List<MeetingFile> get files {
    final list = _filesByKey.values.toList()
      ..sort((a, b) {
        final cmp = b.createdAt.compareTo(a.createdAt);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });
    return List.unmodifiable(list);
  }

  List<FileUploadTask> get uploads => List.unmodifiable(
    _uploads.where((u) => u.phase != FileUploadPhase.completed),
  );

  FileDownloadState downloadStateOf(String catalogKey) =>
      _downloadsByKey[catalogKey] ?? FileDownloadState(catalogKey: catalogKey);

  bool isOwnedP2pShare(MeetingFile file) =>
      _service?.isOwnedShare(file) ?? false;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void setPanelOpen(bool open) {
    if (_panelOpen == open) return;
    _panelOpen = open;
    if (open && _unreadCount > 0) {
      _unreadCount = 0;
    }
    _publish();
  }

  void _onAccountChanged() {
    if (_disposed) return;
    final nextUser = _session?.user?.id;
    if (_boundUserId != null && nextUser != _boundUserId) {
      unawaited(_teardownRoom(notifyServer: false));
    }
  }

  void _onRoomSessionChanged() {
    if (_disposed) return;
    _syncActiveRoom();
  }

  void _syncActiveRoom() {
    final rs = roomSession;
    final api = _api;
    if (rs == null || api == null) return;

    if (rs.phase == RoomSessionPhase.reconnecting) {
      _wasReconnecting = true;
      _publish();
      return;
    }

    if (rs.phase == RoomSessionPhase.closed ||
        rs.phase == RoomSessionPhase.idle ||
        rs.phase == RoomSessionPhase.leaving) {
      if (_boundRoomId != null ||
          _filesByKey.isNotEmpty ||
          _uploads.isNotEmpty) {
        unawaited(_teardownRoom(notifyServer: false));
      }
      return;
    }

    if (rs.phase == RoomSessionPhase.joined && rs.room != null) {
      final room = rs.room!;
      final userId = currentUserId;
      if (_boundRoomId != room.roomId ||
          (_boundUserId != null && _boundUserId != userId)) {
        unawaited(_bindNewRoom(room.roomId, room.databaseRoomId, userId));
        return;
      }
      _boundDatabaseRoomId = room.databaseRoomId ?? _boundDatabaseRoomId;
      if (_wasReconnecting) {
        _wasReconnecting = false;
        unawaited(refreshCatalog());
      }
    }
  }

  Future<void> _bindNewRoom(
    String roomId,
    int? dbRoomId,
    int? userId,
  ) async {
    await _teardownRoom(notifyServer: false);
    if (_disposed) return;

    final epoch = ++_roomEpoch;
    _boundRoomId = roomId;
    _boundDatabaseRoomId = dbRoomId;
    _boundUserId = userId;
    _wasReconnecting = false;

    final api = _api!;
    _subs.add(
      api.onFilesDelta(roomId, (delta) {
        if (_disposed || epoch != _roomEpoch) return;
        _applyDelta(delta);
      }),
    );
    _subs.add(
      api.onFilesResync(roomId, () {
        if (_disposed || epoch != _roomEpoch) return;
        unawaited(refreshCatalog());
      }),
    );
    _subs.add(
      api.onP2pOffer(roomId, (offer) {
        if (_disposed || epoch != _roomEpoch) return;
        unawaited(_handleIncomingOffer(offer, epoch));
      }),
    );
    _subs.add(
      api.onP2pAnswer(roomId, (answer) {
        if (_disposed || epoch != _roomEpoch) return;
        _service?.handleIncomingP2pAnswer(answer);
      }),
    );
    _subs.add(
      api.onP2pUnavailable(roomId, (body) {
        if (_disposed || epoch != _roomEpoch) return;
        final fid = body['fileId'];
        if (fid is int) {
          final key = 'rtc:$fid';
          _downloadCancelTokens.remove(key)?.cancel();
          _downloadsByKey[key] = FileDownloadState(
            catalogKey: key,
            phase: FileDownloadPhase.failed,
            errorMessage: 'Người chia sẻ đã rời phòng hoặc ngừng chia sẻ tệp.',
          );
          _publish();
        }
      }),
    );

    _publish();
    await _loadServerCapabilities(epoch);
    if (_disposed || epoch != _roomEpoch) return;
    await refreshCatalog();
  }

  Future<void> _teardownRoom({required bool notifyServer}) async {
    final prevRoom = _boundRoomId;
    _roomEpoch++;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();

    for (final token in _uploadCancelTokens.values) {
      token.cancel();
    }
    _uploadCancelTokens.clear();

    for (final token in _downloadCancelTokens.values) {
      token.cancel();
    }
    _downloadCancelTokens.clear();

    _boundRoomId = null;
    _boundDatabaseRoomId = null;
    _boundUserId = null;
    _catalogVersion = null;
    _loadingCatalog = false;
    _syncingCatalog = false;
    _catalogError = null;
    _filesByKey.clear();
    _uploads.clear();
    _downloadsByKey.clear();
    _unreadCount = 0;
    _configLoaded = false;

    await _service?.clearRoomSession(
      roomId: prevRoom,
      notifyServer: notifyServer,
    );
    _publish();
  }

  Future<void> _loadServerCapabilities(int epoch) async {
    final api = _api;
    if (api == null) return;

    final welcomeCaps = api.signal.capabilities;
    if (welcomeCaps != null) {
      if (welcomeCaps['rtcFiles'] is bool) {
        _rtcFilesEnabled = welcomeCaps['rtcFiles'] as bool;
      }
      if (welcomeCaps['serverFiles'] is bool) {
        _serverFilesEnabled = welcomeCaps['serverFiles'] as bool;
      }
    }

    try {
      final cfg = await api.apiClient.getServerConfig();
      if (_disposed || epoch != _roomEpoch) return;
      if (cfg['serverFiles'] is bool) {
        _serverFilesEnabled = cfg['serverFiles'] as bool;
      }
      if (cfg['maxWebFileBytes'] is int && (cfg['maxWebFileBytes'] as int) > 0) {
        _maxFileBytes = cfg['maxWebFileBytes'] as int;
      }
      if (cfg['maxWebStoredFileBytes'] is int) {
        _maxStoredBytes = cfg['maxWebStoredFileBytes'] as int;
      }
      _configLoaded = true;
    } catch (_) {
      // Giữ cấu hình mặc định nếu endpoint config tạm không phản hồi.
    }
  }

  Future<List<dynamic>> _ensureIceServers() async {
    if (_iceServers.isNotEmpty) return _iceServers;
    final api = _api;
    final roomId = _boundRoomId;
    if (api == null || roomId == null) return const [];
    try {
      final res = await api.signal.request(
        'ICE_CONFIG',
        const {},
        roomId: roomId,
        expected: 'ICE_REPLY',
      );
      final list = res['iceServers'];
      if (list is List) {
        _iceServers = list;
        return _iceServers;
      }
    } catch (_) {
      try {
        final httpRes = await api.apiClient.get('ice');
        final list = httpRes['iceServers'];
        if (list is List) {
          _iceServers = list;
          return _iceServers;
        }
      } catch (_) {}
    }
    return const [];
  }

  Future<void> _handleIncomingOffer(P2pFileOfferEvent offer, int epoch) async {
    final roomId = _boundRoomId;
    final svc = _service;
    if (roomId == null || svc == null) return;
    final ice = await _ensureIceServers();
    if (_disposed || epoch != _roomEpoch) return;
    await svc.handleIncomingP2pOffer(
      roomId: roomId,
      offer: offer,
      rawIceServers: ice,
    );
  }

  /// Tải toàn bộ danh mục tệp hiện tại từ trang 0 (`FILES_WATCH`).
  Future<void> refreshCatalog() async {
    final api = _api;
    final roomId = _boundRoomId;
    if (_disposed || api == null || roomId == null || _syncingCatalog) return;

    _syncingCatalog = true;
    _loadingCatalog = _filesByKey.isEmpty;
    _catalogError = null;
    final epoch = _roomEpoch;
    _publish();

    try {
      var attempts = 0;
      while (attempts < 3) {
        attempts++;
        final collected = <String, MeetingFile>{};
        var offset = 0;
        int? targetVersion;
        var gapDetected = false;

        while (true) {
          try {
            final page = await api.watchFiles(
              roomId: roomId,
              offset: offset,
              version: targetVersion,
            );
            if (_disposed || epoch != _roomEpoch) return;
            targetVersion ??= page.version;
            if (page.version != null && targetVersion != page.version) {
              gapDetected = true;
              break;
            }
            for (final f in page.files) {
              collected[f.catalogKey] = f;
            }
            if (!page.more || page.next == null || page.files.isEmpty) {
              _filesByKey
                ..clear()
                ..addAll(collected);
              _catalogVersion = targetVersion;
              _catalogError = null;
              return;
            }
            offset = page.next!;
          } on ApiException catch (e) {
            if (e.code == 'FILE_VERSION_GAP') {
              gapDetected = true;
              break;
            }
            rethrow;
          }
        }
        if (!gapDetected) break;
      }
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      _catalogError = _messageForError(e);
    } catch (_) {
      if (_disposed || epoch != _roomEpoch) return;
      _catalogError = 'Không thể tải danh sách tệp của phòng.';
    } finally {
      _syncingCatalog = false;
      if (!_disposed && epoch == _roomEpoch) {
        _loadingCatalog = false;
        _publish();
      }
    }
  }

  void _applyDelta(FileDelta delta) {
    if (_catalogVersion == null || delta.baseVersion != _catalogVersion) {
      unawaited(refreshCatalog());
      return;
    }
    for (final removedKey in delta.removed) {
      _filesByKey.remove(removedKey);
    }
    final myId = currentUserId;
    var addedFromOthers = 0;
    for (final added in delta.added) {
      final isNew = !_filesByKey.containsKey(added.catalogKey);
      _filesByKey[added.catalogKey] = added;
      if (isNew && (myId == null || added.userId != myId)) {
        addedFromOthers++;
      }
    }
    _catalogVersion = delta.version;
    if (!_panelOpen && addedFromOthers > 0) {
      _unreadCount += addedFromOthers;
    }
    _publish();
  }

  // ---------------------------------------------------------------------------
  // Chọn tệp từ hệ điều hành & Tự động Gửi (MMRF HTTPS hoặc P2P DataChannel)
  // ---------------------------------------------------------------------------

  /// Mở hộp thoại chọn tệp gốc của hệ điều hành và bắt đầu gửi ngay các tệp được chọn.
  Future<String?> pickAndSendFiles() async {
    if (!isConnectedRoom || _service == null) {
      return 'Chưa kết nối phòng họp trên máy chủ.';
    }
    if (_pickingFiles) return null;

    _pickingFiles = true;
    _publish();
    List<PickedLocalFile> picked;
    try {
      picked = await _service.picker.pickFiles();
    } catch (_) {
      return 'Không thể mở trình chọn tệp trên thiết bị.';
    } finally {
      _pickingFiles = false;
      _publish();
    }

    if (picked.isEmpty || _disposed || !isConnectedRoom) return null;

    if (!_configLoaded) {
      await _loadServerCapabilities(_roomEpoch);
    }

    final roomId = _boundRoomId!;
    final dbRoomId =
        _boundDatabaseRoomId ?? roomSession?.room?.databaseRoomId ?? 0;
    String? validationNotice;

    for (final item in picked) {
      final file = File(item.path);
      if (!await file.exists()) {
        validationNotice = 'Không đọc được tệp "${item.name}".';
        continue;
      }
      final size = await file.length();
      if (size <= 0) {
        validationNotice = 'Tệp "${item.name}" đang trống (0 byte).';
        continue;
      }
      if (size > _maxFileBytes) {
        final limitMb = (_maxFileBytes / (1024 * 1024)).round();
        validationNotice =
            'Tệp "${item.name}" vượt quá giới hạn dung lượng ($limitMb MB).';
        continue;
      }

      final useMmrf = _shouldUseMmrfForSize(size);
      final task = FileUploadTask(
        uuid: MmrfFrame.generateUuid(),
        roomIdentity: roomId,
        databaseRoomId: dbRoomId,
        localPath: item.path,
        fileName: item.name,
        mimeType: FileService.guessMimeType(item.name),
        sizeBytes: size,
        transport: useMmrf ? 'server' : 'rtc',
      );
      _uploads.insert(0, task);
    }

    _publish();
    unawaited(_pumpUploadQueue());
    return validationNotice;
  }

  bool _shouldUseMmrfForSize(int sizeBytes) {
    if (_serverFilesEnabled &&
        _maxStoredBytes > 0 &&
        sizeBytes <= _maxStoredBytes) {
      return true;
    }
    if (_rtcFilesEnabled) {
      return false;
    }
    return _serverFilesEnabled;
  }

  Future<void> _pumpUploadQueue() async {
    if (_processingUploadQueue || _disposed) return;
    _processingUploadQueue = true;
    try {
      while (!_disposed && isConnectedRoom) {
        final nextIndex = _uploads.lastIndexWhere(
          (u) => u.phase == FileUploadPhase.queued,
        );
        if (nextIndex < 0) break;
        await _executeUpload(_uploads[nextIndex].uuid, resume: false);
      }
    } finally {
      _processingUploadQueue = false;
    }
  }

  Future<void> _executeUpload(String uuid, {required bool resume}) async {
    final svc = _service;
    final currentRoomId = _boundRoomId;
    if (svc == null || currentRoomId == null) return;

    final idx = _uploads.indexWhere((u) => u.uuid == uuid);
    if (idx < 0) return;
    var task = _uploads[idx];

    // Từ chối tiếp tục nếu roomIdentity đã đổi sang phiên phòng khác.
    if (task.roomIdentity != currentRoomId) {
      _updateUpload(
        uuid,
        (t) => t.copyWith(
          phase: FileUploadPhase.failed,
          resumable: false,
          errorMessage: 'Phiên phòng đã thay đổi. Vui lòng chọn gửi lại tệp mới.',
        ),
      );
      return;
    }

    final token = FileCancelToken();
    _uploadCancelTokens[uuid] = token;
    final epoch = _roomEpoch;

    try {
      final sourceFile = File(task.localPath);
      if (!await sourceFile.exists()) {
        throw const ApiException('FILE_MISSING');
      }

      String checksum = task.checksum ?? '';
      if (checksum.isEmpty) {
        _updateUpload(
          uuid,
          (t) => t.copyWith(phase: FileUploadPhase.hashing, clearError: true),
        );
        checksum = await svc.computeSha256(sourceFile);
        if (_disposed || epoch != _roomEpoch || token.isCancelled) {
          throw const ApiException('CANCELLED');
        }
        task = _updateUpload(uuid, (t) => t.copyWith(checksum: checksum))!;
      }

      _updateUpload(
        uuid,
        (t) => t.copyWith(phase: FileUploadPhase.uploading, clearError: true),
      );

      MeetingFile registered;
      if (task.transport == 'server' && task.databaseRoomId > 0) {
        try {
          registered = await svc.uploadViaMmrf(
            uuid: task.uuid,
            databaseRoomId: task.databaseRoomId,
            roomIdentity: task.roomIdentity,
            sourceFile: sourceFile,
            originalName: task.fileName,
            mimeType: task.mimeType,
            sizeBytes: task.sizeBytes,
            checksum: checksum,
            resume: resume,
            cancelToken: token,
            onProgress: (sent, _) {
              if (!_disposed && epoch == _roomEpoch) {
                _updateUpload(uuid, (t) => t.copyWith(sentBytes: sent));
              }
            },
          );
        } on ApiException catch (e) {
          // Nếu máy chủ từ chối lưu bản sao vì giới hạn lưu trữ = 0 nhưng hỗ trợ P2P RTC:
          if (_rtcFilesEnabled &&
              const {
                'FILES_DISABLED',
                'STORAGE_LIMIT',
                'QUOTA_EXCEEDED',
                'FILE_TOO_LARGE',
              }.contains(e.code)) {
            final share = await svc.shareViaP2p(
              roomId: task.roomIdentity,
              sourceFile: sourceFile,
              originalName: task.fileName,
              mimeType: task.mimeType,
              sizeBytes: task.sizeBytes,
              checksum: checksum,
            );
            registered = share.metadata;
          } else {
            rethrow;
          }
        }
      } else {
        final share = await svc.shareViaP2p(
          roomId: task.roomIdentity,
          sourceFile: sourceFile,
          originalName: task.fileName,
          mimeType: task.mimeType,
          sizeBytes: task.sizeBytes,
          checksum: checksum,
        );
        registered = share.metadata;
      }

      if (_disposed || epoch != _roomEpoch) return;
      _filesByKey[registered.catalogKey] = registered;
      _downloadsByKey[registered.catalogKey] = FileDownloadState(
        catalogKey: registered.catalogKey,
        phase: FileDownloadPhase.completed,
        receivedBytes: registered.sizeBytes,
        totalBytes: registered.sizeBytes,
        savedPath: task.localPath,
      );
      _uploads.removeWhere((u) => u.uuid == uuid);
      _publish();
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      if (e.code == 'CANCELLED' || token.isCancelled) {
        _uploads.removeWhere((u) => u.uuid == uuid);
        _publish();
        return;
      }
      final canResume =
          task.transport == 'server' &&
          (e.retryable ||
              e.code == 'INCOMPLETE_TRANSFER' ||
              e.code == 'TRANSFER_INTERRUPTED');
      _updateUpload(
        uuid,
        (t) => t.copyWith(
          phase: FileUploadPhase.failed,
          resumable: canResume,
          errorMessage: _messageForError(e),
        ),
      );
    } catch (_) {
      if (_disposed || epoch != _roomEpoch) return;
      _updateUpload(
        uuid,
        (t) => t.copyWith(
          phase: FileUploadPhase.failed,
          resumable: task.transport == 'server',
          errorMessage: 'Không thể gửi tệp. Vui lòng thử lại.',
        ),
      );
    } finally {
      _uploadCancelTokens.remove(uuid);
    }
  }

  FileUploadTask? _updateUpload(
    String uuid,
    FileUploadTask Function(FileUploadTask) updater,
  ) {
    final i = _uploads.indexWhere((u) => u.uuid == uuid);
    if (i < 0) return null;
    final next = updater(_uploads[i]);
    _uploads[i] = next;
    _publish();
    return next;
  }

  /// Hủy một lượt gửi tệp đang chạy hoặc xóa một mục gửi lỗi khỏi danh sách.
  Future<void> cancelUpload(String uuid) async {
    final token = _uploadCancelTokens.remove(uuid);
    if (token != null) {
      token.cancel();
    }
    final idx = _uploads.indexWhere((u) => u.uuid == uuid);
    if (idx >= 0) {
      final task = _uploads.removeAt(idx);
      _publish();
      if (task.transport == 'server') {
        await _service?.cancelMmrfUpload(uuid);
      }
    }
  }

  /// Tiếp tục hoặc thử lại một lượt gửi tệp bị gián đoạn.
  Future<void> retryUpload(String uuid) async {
    final idx = _uploads.indexWhere((u) => u.uuid == uuid);
    if (idx < 0 || !isConnectedRoom) return;
    final task = _uploads[idx];
    if (task.isActive) return;
    await _executeUpload(uuid, resume: task.resumable);
  }

  /// Ngừng chia sẻ một tệp P2P do chính mình đang chia sẻ (`P2P_RTC_UNSHARE`).
  Future<void> stopSharingP2pFile(MeetingFile file) async {
    final roomId = _boundRoomId;
    final svc = _service;
    if (roomId == null || svc == null || !isConnectedRoom) return;
    await svc.unshareP2p(roomId: roomId, fileId: file.id);
    _filesByKey.remove(file.catalogKey);
    _publish();
  }

  // ---------------------------------------------------------------------------
  // Tải tệp về & Mở bảng Chia sẻ / Lưu tệp hệ điều hành
  // ---------------------------------------------------------------------------

  /// Tải tệp theo đúng `file.transport` (`server` qua MMRF, `rtc` qua P2P DataChannel),
  /// đối chiếu SHA-256 rồi mở bảng Chia sẻ / Lưu tệp gốc của hệ điều hành.
  Future<void> downloadAndExport(
    MeetingFile file, {
    Rect? sharePositionOrigin,
    bool export = true,
  }) async {
    final svc = _service;
    final roomId = _boundRoomId;
    if (svc == null || roomId == null || !isConnectedRoom) return;

    final key = file.catalogKey;
    final current = _downloadsByKey[key];
    if (current?.phase == FileDownloadPhase.downloading) return;

    // Nếu tệp đã tải về (hoặc là tệp gốc trên máy mình) và vẫn còn trên ổ đĩa -> mở chia sẻ/lưu ngay!
    if (current?.savedPath case final existingPath?) {
      if (await File(existingPath).exists()) {
        if (!export) return;
        await svc.exporter.exportFile(
          filePath: existingPath,
          fileName: file.originalName,
          mimeType: file.mimeType,
          sharePositionOrigin: sharePositionOrigin,
        );
        return;
      }
    }
    if (svc.shareForFileId(file.id) case final localShare?
        when file.transport == 'rtc') {
      if (await File(localShare.localPath).exists()) {
        await svc.exporter.exportFile(
          filePath: localShare.localPath,
          fileName: file.originalName,
          mimeType: file.mimeType,
          sharePositionOrigin: sharePositionOrigin,
        );
        return;
      }
    }

    final token = FileCancelToken();
    _downloadCancelTokens[key] = token;
    final epoch = _roomEpoch;

    _downloadsByKey[key] = FileDownloadState(
      catalogKey: key,
      phase: FileDownloadPhase.downloading,
      receivedBytes: 0,
      totalBytes: file.sizeBytes,
    );
    _publish();

    try {
      File saved;
      if (file.transport == 'rtc') {
        final ice = await _ensureIceServers();
        if (_disposed || epoch != _roomEpoch) return;
        saved = await svc.downloadViaP2p(
          roomId: roomId,
          file: file,
          rawIceServers: ice,
          cancelToken: token,
          onProgress: (rx, total) {
            if (!_disposed && epoch == _roomEpoch) {
              _downloadsByKey[key] = FileDownloadState(
                catalogKey: key,
                phase: FileDownloadPhase.downloading,
                receivedBytes: rx,
                totalBytes: total,
              );
              _publish();
            }
          },
        );
      } else {
        saved = await svc.downloadViaMmrf(
          roomIdentity: roomId,
          file: file,
          cancelToken: token,
          onProgress: (rx, total) {
            if (!_disposed && epoch == _roomEpoch) {
              _downloadsByKey[key] = FileDownloadState(
                catalogKey: key,
                phase: FileDownloadPhase.downloading,
                receivedBytes: rx,
                totalBytes: total,
              );
              _publish();
            }
          },
        );
      }

      if (_disposed || epoch != _roomEpoch) return;
      _downloadsByKey[key] = FileDownloadState(
        catalogKey: key,
        phase: FileDownloadPhase.completed,
        receivedBytes: file.sizeBytes,
        totalBytes: file.sizeBytes,
        savedPath: saved.path,
      );
      _publish();

      if (!export) return;
      await svc.exporter.exportFile(
        filePath: saved.path,
        fileName: file.originalName,
        mimeType: file.mimeType,
        sharePositionOrigin: sharePositionOrigin,
      );
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      if (e.code == 'CANCELLED' || token.isCancelled) {
        _downloadsByKey[key] = FileDownloadState(catalogKey: key);
      } else {
        _downloadsByKey[key] = FileDownloadState(
          catalogKey: key,
          phase: FileDownloadPhase.failed,
          errorMessage: _messageForError(e),
        );
      }
      _publish();
    } catch (_) {
      if (_disposed || epoch != _roomEpoch) return;
      _downloadsByKey[key] = FileDownloadState(
        catalogKey: key,
        phase: FileDownloadPhase.failed,
        errorMessage: 'Không thể tải tệp về thiết bị.',
      );
      _publish();
    } finally {
      _downloadCancelTokens.remove(key);
    }
  }

  void cancelDownload(String catalogKey) {
    _downloadCancelTokens.remove(catalogKey)?.cancel();
    _downloadsByKey[catalogKey] = FileDownloadState(catalogKey: catalogKey);
    _publish();
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  static String _messageForError(ApiException e) => switch (e.code) {
    'FILES_DISABLED' => 'Chức năng chia sẻ tệp hiện đang tắt trên máy chủ.',
    'TRANSFER_BUSY' => 'Lượt truyền đang bận trên máy chủ. Vui lòng thử lại sau.',
    'CHECKSUM_MISMATCH' => 'Tệp bị hỏng trong quá trình truyền (lệch SHA-256).',
    'P2P_FILE_UNAVAILABLE' =>
      'Không kết nối được với người chia sẻ hoặc họ đã rời phòng.',
    'FILE_MISSING' => 'Không tìm thấy tệp gốc trên thiết bị.',
    'FILE_CHANGED' => 'Tệp gốc đã thay đổi trong lúc đang gửi.',
    'RATE_LIMIT' => 'Bạn thao tác quá nhanh. Vui lòng chờ ít giây.',
    'TIMEOUT' => 'Hết thời gian chờ phản hồi khi truyền tệp.',
    'CONNECTION_CLOSED' || 'NETWORK_ERROR' => 'Mất kết nối mạng khi truyền tệp.',
    _ => e.message.isNotEmpty ? e.message : 'Lỗi truyền tệp (${e.code}).',
  };

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    roomSession?.removeListener(_onRoomSessionChanged);
    _session?.removeListener(_onAccountChanged);
    unawaited(_teardownRoom(notifyServer: true));
    super.dispose();
  }
}
