import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../model/recording.dart';
import '../services/recording_service.dart';
import '../services/session_service.dart';

/// Nhóm hiển thị bản ghi theo mốc thời gian (Hôm nay, Hôm qua, Trước đó).
final class RecordingGroup {
  const RecordingGroup({required this.title, required this.items});

  final String title;
  final List<RecordingModel> items;
}

/// Quản lý trạng thái thư viện Bản ghi, tìm kiếm thời gian thực, chọn video, chia sẻ, xóa
/// và đồng bộ an toàn theo vòng đời tài khoản đăng nhập.
final class RecordingController extends ChangeNotifier {
  RecordingController({
    required SessionService session,
    RecordingService? service,
    DateTime Function()? clock,
  }) : _session = session,
       _ownsService = service == null,
       _service = service ?? RecordingService(session.api.config),
       _clock = clock ?? DateTime.now {
    _session.addListener(_onSessionChanged);
    _librarySub = _service.onLibraryChanged.listen(_onServiceLibraryChanged);
    _syncSessionState(initial: true);
  }

  final SessionService _session;
  final RecordingService _service;
  final bool _ownsService;
  final DateTime Function() _clock;
  late final StreamSubscription<int> _librarySub;

  RecordingService get service => _service;

  int? _activeUserId;
  int _generation = 0;
  int _suppressLibraryEventDepth = 0;
  bool _disposed = false;
  bool _loading = false;
  bool _refreshing = false;
  String _query = '';
  String? _errorMessage;

  List<RecordingModel> _managedItems = const <RecordingModel>[];
  final List<RecordingModel> _externalSessionItems = <RecordingModel>[];

  bool get loading => _loading;
  bool get refreshing => _refreshing;
  String get query => _query;
  String? get errorMessage => _errorMessage;
  int? get activeUserId => _activeUserId;

  /// Toàn bộ bản ghi trong phiên hiện tại (gồm thư viện của tài khoản và video mở tạm), mới nhất lên đầu.
  List<RecordingModel> get allRecordings {
    if (_externalSessionItems.isEmpty) {
      return _managedItems;
    }
    final combined = <RecordingModel>[
      ..._externalSessionItems,
      ..._managedItems,
    ]..sort(_compareNewestFirst);
    return List<RecordingModel>.unmodifiable(combined);
  }

  int get totalCount => _managedItems.length + _externalSessionItems.length;
  int get managedCount => _managedItems.length;
  int get externalCount => _externalSessionItems.length;

  /// Danh sách sau khi lọc thời gian thực theo `query` (có dấu, không dấu, hoa/thường, ngày).
  List<RecordingModel> get filteredRecordings {
    final source = allRecordings;
    if (_query.trim().isEmpty) return source;
    return List<RecordingModel>.unmodifiable(
      source.where((item) => RecordingSearch.matches(item, _query)),
    );
  }

  bool get isLibraryEmpty => totalCount == 0;

  bool get hasActiveQuery => _query.trim().isNotEmpty;

  bool get hasNoSearchResults =>
      hasActiveQuery && filteredRecordings.isEmpty && _errorMessage == null;

  /// Phân nhóm danh sách đã lọc theo Hôm nay, Hôm qua và Trước đó.
  List<RecordingGroup> get groupedRecordings {
    final items = filteredRecordings;
    if (items.isEmpty) return const <RecordingGroup>[];

    final nowLocal = _clock().toLocal();
    final todayStart = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));

    final today = <RecordingModel>[];
    final yesterday = <RecordingModel>[];
    final earlier = <RecordingModel>[];

    for (final item in items) {
      final local = item.recordedAt.toLocal();
      final dayStart = DateTime(local.year, local.month, local.day);
      if (!dayStart.isBefore(todayStart)) {
        today.add(item);
      } else if (!dayStart.isBefore(yesterdayStart)) {
        yesterday.add(item);
      } else {
        earlier.add(item);
      }
    }

    return <RecordingGroup>[
      if (today.isNotEmpty) RecordingGroup(title: 'Hôm nay', items: today),
      if (yesterday.isNotEmpty)
        RecordingGroup(title: 'Hôm qua', items: yesterday),
      if (earlier.isNotEmpty) RecordingGroup(title: 'Trước đó', items: earlier),
    ];
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    _syncSessionState(initial: false);
  }

  void _syncSessionState({required bool initial}) {
    final nextUserId = _session.signedIn ? _session.user?.id : null;
    if (!initial && nextUserId == _activeUserId) return;

    final previousUserId = _activeUserId;
    _activeUserId = nextUserId;
    _generation++;

    // Dọn ngay dữ liệu của tài khoản trước đó để không bao giờ lộ bản ghi khi đổi tài khoản.
    if (previousUserId != null) {
      unawaited(_service.clearSessionThumbnails(previousUserId));
    }
    _managedItems = const <RecordingModel>[];
    _externalSessionItems.clear();
    _query = '';
    _errorMessage = null;
    _refreshing = false;

    if (nextUserId != null && nextUserId > 0) {
      _loading = true;
      _publish();
      unawaited(_loadForGeneration(nextUserId, _generation, isRefresh: false));
    } else {
      _loading = false;
      if (!initial) {
        _publish();
      }
    }
  }

  void _onServiceLibraryChanged(int changedUserId) {
    if (_disposed ||
        _suppressLibraryEventDepth > 0 ||
        _activeUserId == null ||
        _activeUserId != changedUserId) {
      return;
    }
    unawaited(refresh());
  }

  /// Được gọi khi người dùng mở/quay lại tab Bản ghi hoặc ứng dụng trở lại tiền cảnh.
  Future<void> activate() => refresh();

  /// Làm mới danh sách bản ghi và kiểm tra lại trạng thái tệp thực tế.
  Future<void> refresh() async {
    if (_disposed) return;
    final userId = _activeUserId;
    final currentGen = ++_generation;

    if (userId == null || userId <= 0) {
      await _verifyExternalItemsInPlace(currentGen);
      _loading = false;
      _refreshing = false;
      _publish();
      return;
    }

    if (_managedItems.isEmpty && _externalSessionItems.isEmpty) {
      _loading = true;
    } else {
      _refreshing = true;
    }
    _errorMessage = null;
    _publish();

    await _loadForGeneration(userId, currentGen, isRefresh: true);
  }

  Future<void> _loadForGeneration(
    int userId,
    int generation, {
    required bool isRefresh,
  }) async {
    try {
      final loaded = await _service.loadRecordings(userId);
      if (_disposed || generation != _generation || _activeUserId != userId) {
        return;
      }
      _managedItems = loaded;
      if (isRefresh && _externalSessionItems.isNotEmpty) {
        await _verifyExternalItemsInPlace(generation);
      }
      if (_disposed || generation != _generation || _activeUserId != userId) {
        return;
      }
      _errorMessage = null;
    } on RecordingException catch (e) {
      if (_disposed || generation != _generation || _activeUserId != userId) {
        return;
      }
      _errorMessage = e.message;
    } catch (_) {
      if (_disposed || generation != _generation || _activeUserId != userId) {
        return;
      }
      _errorMessage = 'Không thể đọc dữ liệu bản ghi trên thiết bị.';
    } finally {
      if (!_disposed && generation == _generation && _activeUserId == userId) {
        _loading = false;
        _refreshing = false;
        _publish();
      }
    }
  }

  Future<void> _verifyExternalItemsInPlace(int generation) async {
    if (_externalSessionItems.isEmpty) return;
    final updated = <RecordingModel>[];
    for (final item in List<RecordingModel>.of(_externalSessionItems)) {
      final verified = await _service.verifyRecordingFile(item);
      if (_disposed || generation != _generation) return;
      updated.add(verified);
    }
    _externalSessionItems
      ..clear()
      ..addAll(updated);
  }

  /// Cập nhật từ khóa tìm kiếm theo thời gian thực.
  void setQuery(String value) {
    if (_disposed || _query == value) return;
    _query = value;
    _publish();
  }

  /// Xóa từ khóa tìm kiếm để khôi phục toàn bộ danh sách.
  void clearQuery() {
    if (_disposed || _query.isEmpty) return;
    _query = '';
    _publish();
  }

  /// Chốt chủ sở hữu trước khi mở bộ ghi. Thư viện tự cập nhật qua onLibraryChanged.
  Future<RecordingDraft> prepareCapture({
    required String meetingName,
    required String meetingId,
    DateTime? recordedAt,
  }) async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId <= 0) {
      throw const RecordingException(
        RecordingErrorCode.unauthenticated,
        'Cần đăng nhập tài khoản để ghi hình cuộc họp.',
      );
    }
    final draft = await _service.prepareCapture(
      userId: userId,
      meetingName: meetingName,
      meetingId: meetingId,
      recordedAt: recordedAt ?? _clock(),
    );
    if (_disposed || _activeUserId != userId) {
      await draft.discard();
      throw const RecordingException(
        RecordingErrorCode.unauthorizedAccount,
        'Tài khoản đã thay đổi. Vui lòng bắt đầu ghi hình lại.',
      );
    }
    return draft;
  }

  /// Đăng ký bản ghi cuộc họp đã hoàn tất cho tài khoản hiện tại.
  Future<RecordingModel> registerCompletedRecording({
    required String sourceFilePath,
    required String meetingName,
    String? meetingId,
    DateTime? recordedAt,
    Duration? duration,
    bool deleteSourceAfterCopy = false,
  }) async {
    final userId = _activeUserId;
    if (userId == null || userId <= 0) {
      throw const RecordingException(
        RecordingErrorCode.unauthenticated,
        'Cần đăng nhập tài khoản để lưu bản ghi cuộc họp.',
      );
    }
    _suppressLibraryEventDepth++;
    final RecordingModel created;
    try {
      created = await _service.registerCompletedRecording(
        userId: userId,
        sourceFilePath: sourceFilePath,
        meetingName: meetingName,
        meetingId: meetingId,
        recordedAt: recordedAt,
        duration: duration,
        deleteSourceAfterCopy: deleteSourceAfterCopy,
      );
    } finally {
      _suppressLibraryEventDepth--;
    }
    if (!_disposed && _activeUserId == userId) {
      await refresh();
    }
    return created;
  }

  /// Chọn một tệp video MP4 có sẵn trên thiết bị vào phiên hiện tại để xem và kiểm thử.
  Future<RecordingModel?> pickExternalVideo() async {
    if (_disposed) return null;
    final userId = _activeUserId ?? 0;
    final expectedGen = _generation;
    final picked = await _service.pickExternalVideo(userId: userId);
    if (picked == null || _disposed || expectedGen != _generation) {
      return null;
    }

    _externalSessionItems.removeWhere(
      (e) => e.id == picked.id || e.filePath == picked.filePath,
    );
    _externalSessionItems.insert(0, picked);
    _publish();
    return picked;
  }

  /// Xác minh tệp còn tồn tại và hợp lệ trước khi mở trình phát hoặc xem chi tiết.
  Future<RecordingModel> verifyBeforeAction(RecordingModel item) async {
    final verified = await _service.verifyRecordingFile(item);
    _replaceItemInState(verified);
    return verified;
  }

  /// Ghi nhận thời lượng và kích thước khung hình thực tế từ trình phát video.
  Future<void> updateResolvedPlaybackInfo(
    RecordingModel item, {
    Duration? duration,
    int? width,
    int? height,
  }) async {
    if (_disposed) return;
    final hasNewDuration =
        duration != null &&
        duration > Duration.zero &&
        (item.duration - duration).abs() > const Duration(milliseconds: 250);
    final hasNewSize =
        width != null &&
        height != null &&
        width > 0 &&
        height > 0 &&
        (item.width != width || item.height != height);
    if (!hasNewDuration && !hasNewSize && !item.isCorrupted) return;

    final updated = await _service.updatePlaybackMetadata(
      userId: _activeUserId ?? 0,
      item: item,
      duration: duration,
      width: width,
      height: height,
      isCorrupted: false,
    );
    _replaceItemInState(updated);
  }

  /// Đánh dấu bản ghi bị hỏng hoặc không được trình phát hỗ trợ.
  Future<void> markVideoCorrupted(RecordingModel item) async {
    if (_disposed) return;
    final updated = await _service.updatePlaybackMetadata(
      userId: _activeUserId ?? 0,
      item: item,
      isCorrupted: true,
    );
    _replaceItemInState(updated);
  }

  /// Chia sẻ bản ghi qua bảng chia sẻ của hệ điều hành.
  Future<RecordingShareOutcome> shareRecording(
    RecordingModel item, {
    Rect? sharePositionOrigin,
  }) async {
    final verified = await verifyBeforeAction(item);
    if (verified.isMissing) {
      throw const RecordingException(
        RecordingErrorCode.fileMissing,
        'File đã bị di chuyển hoặc không còn tồn tại.',
      );
    }
    return _service.shareRecording(
      verified,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  /// Xóa an toàn bản ghi thuộc thư viện ứng dụng quản lý của tài khoản hiện tại.
  Future<void> deleteRecording(RecordingModel item) async {
    if (!item.isManaged) {
      throw const RecordingException(
        RecordingErrorCode.externalDeleteForbidden,
        'Không thể xóa tệp video gốc được mở từ bên ngoài thư viện.',
      );
    }
    final userId = _activeUserId;
    if (userId == null || userId <= 0) {
      throw const RecordingException(
        RecordingErrorCode.unauthenticated,
        'Vui lòng đăng nhập để xóa bản ghi.',
      );
    }

    _suppressLibraryEventDepth++;
    try {
      await _service.deleteRecording(userId: userId, recording: item);
    } on RecordingException catch (e) {
      if (e.code == RecordingErrorCode.fileMissing) {
        _replaceItemInState(item.copyWith(isMissing: true));
      }
      rethrow;
    } finally {
      _suppressLibraryEventDepth--;
    }

    if (_disposed || _activeUserId != userId) {
      return;
    }
    _managedItems = List<RecordingModel>.unmodifiable(
      _managedItems.where((e) => e.id != item.id),
    );
    _publish();
  }

  /// Khôi phục bản ghi vừa chuyển vào thùng rác an toàn.
  Future<RecordingModel?> restoreDeletedRecording(String recordingId) async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId <= 0) return null;
    _suppressLibraryEventDepth++;
    final RecordingModel? restored;
    try {
      restored = await _service.restoreDeletedRecording(
        userId: userId,
        recordingId: recordingId,
      );
    } finally {
      _suppressLibraryEventDepth--;
    }
    if (restored != null && !_disposed && _activeUserId == userId) {
      await refresh();
    }
    return restored;
  }

  void _replaceItemInState(RecordingModel updated) {
    if (_disposed) return;
    var changed = false;
    if (updated.isExternal) {
      final idx = _externalSessionItems.indexWhere((e) => e.id == updated.id);
      if (idx >= 0) {
        _externalSessionItems[idx] = updated;
        changed = true;
      }
    } else {
      final idx = _managedItems.indexWhere((e) => e.id == updated.id);
      if (idx >= 0) {
        final next = List<RecordingModel>.of(_managedItems);
        next[idx] = updated;
        _managedItems = List<RecordingModel>.unmodifiable(next);
        changed = true;
      }
    }
    if (changed) {
      _publish();
    }
  }

  static int _compareNewestFirst(RecordingModel a, RecordingModel b) {
    final byTime = b.recordedAt.compareTo(a.recordedAt);
    if (byTime != 0) return byTime;
    return b.fileName.compareTo(a.fileName);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    unawaited(_librarySub.cancel());
    if (_activeUserId != null) {
      unawaited(_service.clearSessionThumbnails(_activeUserId!));
    }
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }
}
