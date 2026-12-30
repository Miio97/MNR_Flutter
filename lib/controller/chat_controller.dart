import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/chat_api.dart';
import '../api/signaling_client.dart';
import '../config.dart';
import '../model/message.dart';
import '../services/room_session_service.dart';
import '../services/session_service.dart';

/// Trạng thái chuyển phát của một mục tin nhắn trên giao diện.
enum ChatDeliveryState { sending, sent, uncertain, failed }

/// Một mục tin nhắn hiển thị trong phòng (gộp tin từ lịch sử, push và nháp đang gửi).
final class ChatEntry {
  final int? serverId;
  final int userId;
  final String displayName;
  final String content;
  final DateTime sentAt;
  final String? clientMessageId;
  final ChatDeliveryState state;
  final String? errorMessage;

  const ChatEntry({
    this.serverId,
    required this.userId,
    required this.displayName,
    required this.content,
    required this.sentAt,
    this.clientMessageId,
    this.state = ChatDeliveryState.sent,
    this.errorMessage,
  });

  factory ChatEntry.fromServer(Message m) => ChatEntry(
    serverId: m.id,
    userId: m.userId,
    displayName: m.displayName,
    content: m.content,
    sentAt: m.sentAt,
    clientMessageId: m.clientMessageId,
    state: ChatDeliveryState.sent,
  );

  bool isMine(int? currentUserId) =>
      currentUserId != null && userId == currentUserId;

  bool get canRetry =>
      clientMessageId != null &&
      (state == ChatDeliveryState.uncertain ||
          state == ChatDeliveryState.failed);

  ChatEntry copyWith({
    int? serverId,
    String? displayName,
    DateTime? sentAt,
    ChatDeliveryState? state,
    String? errorMessage,
    bool clearError = false,
  }) => ChatEntry(
    serverId: serverId ?? this.serverId,
    userId: userId,
    displayName: displayName ?? this.displayName,
    content: content,
    sentAt: sentAt ?? this.sentAt,
    clientMessageId: clientMessageId,
    state: state ?? this.state,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Điều khiển toàn bộ nghiệp vụ Chat trong một phiên phòng họp:
/// - Không có bất kỳ dữ liệu mẫu nào; khởi tạo rỗng hoàn toàn.
/// - Chống trùng cả hai chiều: `CHAT_MESSAGE` tới trước ACK hoặc ACK tới trước push.
/// - Khi timeout, hỏi lại `CHAT_STATUS` trước khi đánh dấu chưa rõ/thử lại với cùng `clientMessageId`.
/// - Phân trang cũ qua `beforeId` và dọn sạch nháp khi kết thúc hoặc đổi phòng.
final class ChatController extends ChangeNotifier {
  ChatController({
    this.roomSession,
    SessionService? session,
    ChatApi? chatApi,
    this.pageSize = ChatApi.defaultHistoryLimit,
    this.maxMessageLength = 2000,
  }) : _session = session ?? roomSession?.session,
       _api =
           chatApi ??
           ((roomSession?.signal ?? session?.signal) != null
               ? ChatApi(signal: (roomSession?.signal ?? session?.signal)!)
               : null) {
    roomSession?.addListener(_onRoomSessionChanged);
    _session?.addListener(_onAccountChanged);
    _syncActiveRoom();
  }

  static const int maxRawInputLength = 4000;
  static const int maxStoredMessages = 500;
  // Loại bỏ ký tự điều khiển trừ CR (\r), LF (\n) và Tab (\t) theo docs/api/chat.md.
  static final RegExp _controlChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
  );

  final RoomSessionService? roomSession;
  final SessionService? _session;
  final ChatApi? _api;
  final int pageSize;
  final int maxMessageLength;

  StreamSubscription<SignalEvent>? _pushSub;
  String? _boundRoomId;
  int? _boundUserId;
  int _roomEpoch = 0;

  final Map<int, ChatEntry> _confirmedById = <int, ChatEntry>{};
  int? _pin;
  ChatEntry? get pinned => _confirmedById[_pin];

  void pin(int? id) {
    if (id != null && !_confirmedById.containsKey(id)) return;
    _pin = id;
    _publish();
  }
  final Map<String, ChatEntry> _draftsByClientId = <String, ChatEntry>{};
  final List<String> _draftOrder = <String>[];

  bool _loadingInitial = false;
  bool _loadingOlder = false;
  bool _hasMoreHistory = false;
  String? _historyError;
  bool _panelOpen = false;
  int _unreadCount = 0;
  bool _wasReconnecting = false;
  bool _disposed = false;

  bool get isConnectedRoom =>
      _api != null &&
      roomSession != null &&
      roomSession!.inRoom &&
      _boundRoomId != null;

  int? get currentUserId => _session?.user?.id;
  String get currentDisplayName =>
      _session?.user?.displayName ??
      roomSession?.selfParticipant?.displayName ??
      'Bạn';

  bool get loadingInitial => _loadingInitial;
  bool get loadingOlder => _loadingOlder;
  bool get hasMoreHistory => _hasMoreHistory;
  String? get historyError => _historyError;
  bool get panelOpen => _panelOpen;
  int get unreadCount => _unreadCount;
  bool get hasUnread => _unreadCount > 0;

  /// Danh sách tin hiển thị từ cũ đến mới: các tin đã có ID server (sắp theo ID tăng dần),
  /// nối tiếp bằng các bản nháp đang gửi / lỗi theo thứ tự người dùng bấm gửi.
  List<ChatEntry> get entries {
    final confirmedIds = _confirmedById.keys.toList()..sort();
    final list = <ChatEntry>[
      for (final id in confirmedIds) _confirmedById[id]!,
      for (final cid in _draftOrder) ?_draftsByClientId[cid],
    ];
    return List.unmodifiable(list);
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  /// Lọc và kiểm tra nội dung tin nhắn trước khi gửi theo quy tắc server.
  static ({String? cleaned, String? error}) sanitizeContent(
    String raw, {
    int maxLength = 2000,
  }) {
    if (raw.length > maxRawInputLength) {
      return (
        cleaned: null,
        error: 'Tin nhắn quá dài (tối đa $maxRawInputLength ký tự thô).',
      );
    }
    final filtered = raw.replaceAll(_controlChars, '').trim();
    if (filtered.isEmpty) {
      return (cleaned: null, error: null);
    }
    if (filtered.length > maxLength) {
      return (
        cleaned: null,
        error: 'Tin nhắn vượt quá giới hạn $maxLength ký tự.',
      );
    }
    return (cleaned: filtered, error: null);
  }

  /// Đánh dấu card Chat đang mở hay đóng để tự xóa bộ đếm tin chưa đọc.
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
      _clearRoomState();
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
          _confirmedById.isNotEmpty ||
          _draftsByClientId.isNotEmpty) {
        _clearRoomState();
      }
      return;
    }

    if (rs.phase == RoomSessionPhase.joined && rs.room != null) {
      final roomId = rs.room!.roomId;
      final userId = currentUserId;
      if (_boundRoomId != roomId ||
          (_boundUserId != null && _boundUserId != userId)) {
        // Phòng mới hoặc phiên mới -> xóa toàn bộ lịch sử & nháp cũ, gắn listener mới.
        _bindNewRoom(roomId, userId);
        return;
      }
      if (_wasReconnecting) {
        _wasReconnecting = false;
        unawaited(_recoverAfterReconnect());
      }
    }
  }

  void _bindNewRoom(String roomId, int? userId) {
    unawaited(_pushSub?.cancel());
    _pushSub = null;
    _roomEpoch++;
    _boundRoomId = roomId;
    _boundUserId = userId;
    _wasReconnecting = false;
    _pin = null;
    _confirmedById.clear();
    _draftsByClientId.clear();
    _draftOrder.clear();
    _loadingInitial = false;
    _loadingOlder = false;
    _hasMoreHistory = false;
    _historyError = null;
    _unreadCount = 0;

    final epoch = _roomEpoch;
    _pushSub = _api!.onMessage(roomId, (msg) {
      if (_disposed || epoch != _roomEpoch) return;
      _handleIncomingMessage(msg);
    });
    _publish();
    unawaited(loadInitialHistory());
  }

  void _clearRoomState() {
    unawaited(_pushSub?.cancel());
    _pushSub = null;
    _roomEpoch++;
    _boundRoomId = null;
    _boundUserId = null;
    _wasReconnecting = false;
    _pin = null;
    _confirmedById.clear();
    _draftsByClientId.clear();
    _draftOrder.clear();
    _loadingInitial = false;
    _loadingOlder = false;
    _hasMoreHistory = false;
    _historyError = null;
    _unreadCount = 0;
    _publish();
  }

  /// Tải trang đầu lịch sử chat (`limit = 50`).
  Future<void> loadInitialHistory() async {
    final api = _api;
    final roomId = _boundRoomId;
    if (_disposed || api == null || roomId == null || _loadingInitial) return;

    final epoch = _roomEpoch;
    _loadingInitial = true;
    _historyError = null;
    _publish();

    try {
      final list = await api.fetchHistory(roomId: roomId, limit: pageSize);
      if (_disposed || epoch != _roomEpoch) return;
      for (final m in list) {
        _mergeServerMessage(m, fromHistory: true);
      }
      _hasMoreHistory = list.length >= pageSize;
      _trimStoreIfNeeded();
      _historyError = null;
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      _historyError = _messageForError(e);
    } catch (_) {
      if (_disposed || epoch != _roomEpoch) return;
      _historyError = 'Không thể tải lịch sử trò chuyện.';
    } finally {
      if (!_disposed && epoch == _roomEpoch) {
        _loadingInitial = false;
        _publish();
      }
    }
  }

  /// Tải trang tin nhắn cũ hơn dựa trên `beforeId` (ID nhỏ nhất hiện có).
  Future<void> loadMoreHistory() async {
    final api = _api;
    final roomId = _boundRoomId;
    if (_disposed ||
        api == null ||
        roomId == null ||
        _loadingOlder ||
        _loadingInitial ||
        !_hasMoreHistory ||
        _confirmedById.isEmpty) {
      return;
    }

    final smallestId = (_confirmedById.keys.toList()..sort()).first;
    final epoch = _roomEpoch;
    _loadingOlder = true;
    _publish();

    try {
      final older = await api.fetchHistory(
        roomId: roomId,
        limit: pageSize,
        beforeId: smallestId,
      );
      if (_disposed || epoch != _roomEpoch) return;
      for (final m in older) {
        _mergeServerMessage(m, fromHistory: true);
      }
      _hasMoreHistory = older.length >= pageSize;
      _trimStoreIfNeeded();
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      _historyError = _messageForError(e);
    } finally {
      if (!_disposed && epoch == _roomEpoch) {
        _loadingOlder = false;
        _publish();
      }
    }
  }

  /// Gửi một tin nhắn mới. Trả về chuỗi lỗi nếu nội dung không hợp lệ hoặc chưa vào phòng.
  Future<String?> send(String rawContent) async {
    final check = sanitizeContent(rawContent, maxLength: maxMessageLength);
    if (check.error != null) return check.error;
    final content = check.cleaned;
    if (content == null) return null;

    if (!isConnectedRoom) {
      return 'Chưa kết nối phòng họp trên máy chủ.';
    }

    final clientId = newId();
    final draft = ChatEntry(
      userId: currentUserId ?? 0,
      displayName: currentDisplayName,
      content: content,
      sentAt: DateTime.now().toUtc(),
      clientMessageId: clientId,
      state: ChatDeliveryState.sending,
    );
    _draftsByClientId[clientId] = draft;
    _draftOrder.add(clientId);
    _publish();

    await _dispatchSend(clientId);
    return null;
  }

  /// Thử gửi lại một tin nhắn bị lỗi / chưa rõ trạng thái với đúng `clientMessageId` cũ.
  Future<void> retry(String clientMessageId) async {
    final existing = _draftsByClientId[clientMessageId];
    if (existing == null || !isConnectedRoom) return;
    if (existing.state == ChatDeliveryState.sending) return;

    // Kiểm tra biên nhận trước khi phát lại trên cùng phiên.
    final recovered = await _checkPendingReceipts([clientMessageId]);
    if (recovered) return;

    final current = _draftsByClientId[clientMessageId];
    if (current == null) return;
    _draftsByClientId[clientMessageId] = current.copyWith(
      state: ChatDeliveryState.sending,
      clearError: true,
    );
    _publish();
    await _dispatchSend(clientMessageId);
  }

  /// Xóa một bản nháp lỗi mà người dùng không muốn gửi lại nữa.
  void discardDraft(String clientMessageId) {
    if (_draftsByClientId.remove(clientMessageId) != null) {
      _draftOrder.remove(clientMessageId);
      _publish();
    }
  }

  Future<void> _dispatchSend(String clientId) async {
    final api = _api;
    final roomId = _boundRoomId;
    final draft = _draftsByClientId[clientId];
    if (api == null || roomId == null || draft == null) return;

    final epoch = _roomEpoch;
    try {
      final ack = await api.sendMessage(
        roomId: roomId,
        send: ChatSend(clientMessageId: clientId, content: draft.content),
      );
      if (_disposed || epoch != _roomEpoch) return;
      _applyAck(ack);
    } on ApiException catch (e) {
      if (_disposed || epoch != _roomEpoch) return;
      // Nếu push của chính mình đã tới trước khi ACK bị lỗi mạng thì bản nháp đã được nâng cấp rồi.
      if (!_draftsByClientId.containsKey(clientId)) return;

      if (e.code == 'TIMEOUT' ||
          e.code == 'CONNECTION_CLOSED' ||
          e.code == 'NETWORK_ERROR') {
        _draftsByClientId[clientId] = _draftsByClientId[clientId]!.copyWith(
          state: ChatDeliveryState.uncertain,
          errorMessage: 'Chưa xác nhận được với máy chủ. Đang kiểm tra…',
        );
        _publish();
        final confirmed = await _checkPendingReceipts([clientId]);
        if (!confirmed &&
            !_disposed &&
            epoch == _roomEpoch &&
            _draftsByClientId.containsKey(clientId)) {
          _draftsByClientId[clientId] = _draftsByClientId[clientId]!.copyWith(
            state: ChatDeliveryState.uncertain,
            errorMessage: 'Máy chủ chưa xác nhận. Bấm Thử lại để gửi lại.',
          );
          _publish();
        }
        return;
      }

      _draftsByClientId[clientId] = _draftsByClientId[clientId]!.copyWith(
        state: ChatDeliveryState.failed,
        errorMessage: _messageForError(e),
      );
      _publish();
    }
  }

  Future<bool> _checkPendingReceipts(List<String> clientIds) async {
    final api = _api;
    final roomId = _boundRoomId;
    if (_disposed || api == null || roomId == null || clientIds.isEmpty) {
      return false;
    }
    final epoch = _roomEpoch;
    try {
      final acks = await api.checkStatus(
        roomId: roomId,
        clientMessageIds: clientIds,
      );
      if (_disposed || epoch != _roomEpoch || acks.isEmpty) return false;
      for (final ack in acks) {
        _applyAck(ack);
      }
      return acks.any((a) => clientIds.contains(a.clientMessageId));
    } catch (_) {
      return false;
    }
  }

  Future<void> _recoverAfterReconnect() async {
    final pendingIds = _draftOrder.toList(growable: false);
    if (pendingIds.isNotEmpty) {
      await _checkPendingReceipts(pendingIds);
    }
    await loadInitialHistory();
  }

  void _applyAck(ChatAck ack) {
    final draft = _draftsByClientId.remove(ack.clientMessageId);
    _draftOrder.remove(ack.clientMessageId);

    if (_confirmedById.containsKey(ack.id)) {
      // Push đã tới trước ACK và đã ghi vào _confirmedById.
      _publish();
      return;
    }

    if (draft != null) {
      _confirmedById[ack.id] = draft.copyWith(
        serverId: ack.id,
        sentAt: ack.sentAt,
        state: ChatDeliveryState.sent,
        clearError: true,
      );
      _trimStoreIfNeeded();
      _publish();
    }
  }

  void Function(Message)? onLiveMessage;

  void _handleIncomingMessage(Message msg) {
    final wasNew = _mergeServerMessage(msg, fromHistory: false);
    if (wasNew && !_isOwnMessage(msg)) {
      onLiveMessage?.call(msg);
      if (!_panelOpen) _unreadCount++;
    }
    _trimStoreIfNeeded();
    _publish();
  }

  bool _isOwnMessage(Message msg) {
    final myId = currentUserId;
    if (myId != null && msg.userId == myId) return true;
    if (msg.clientMessageId != null &&
        _draftsByClientId.containsKey(msg.clientMessageId!)) {
      return true;
    }
    return false;
  }

  /// Hợp nhất tin nhắn có ID từ máy chủ. Trả về `true` nếu đây là tin mới từ người khác.
  bool _mergeServerMessage(Message msg, {required bool fromHistory}) {
    // 1. Nếu là tin của chính mình có clientMessageId khớp nháp đang chờ -> nâng cấp nháp trước ACK!
    final cid = msg.clientMessageId;
    if (cid != null && _draftsByClientId.containsKey(cid)) {
      final myId = currentUserId;
      if (myId == null || myId == 0 || msg.userId == myId) {
        _draftsByClientId.remove(cid);
        _draftOrder.remove(cid);
        _confirmedById[msg.id] = ChatEntry.fromServer(msg);
        return false;
      }
    }

    // 2. Chống trùng theo serverId trong cùng roomId (không dựa vào nội dung).
    if (_confirmedById.containsKey(msg.id)) {
      _confirmedById[msg.id] = ChatEntry.fromServer(msg);
      return false;
    }

    _confirmedById[msg.id] = ChatEntry.fromServer(msg);
    return !fromHistory;
  }

  void _trimStoreIfNeeded() {
    if (_confirmedById.length <= maxStoredMessages) return;
    final sortedIds = _confirmedById.keys.toList()..sort();
    final excess = sortedIds.length - maxStoredMessages;
    for (int i = 0; i < excess; i++) {
      _confirmedById.remove(sortedIds[i]);
    }
    _hasMoreHistory = true;
  }

  static String _messageForError(ApiException e) => switch (e.code) {
    'CHAT_BUSY' ||
    'RATE_LIMIT' => 'Bạn gửi tin quá nhanh. Vui lòng chờ giây lát rồi thử lại.',
    'VALIDATION_ERROR' => 'Nội dung tin nhắn không hợp lệ.',
    'REQUEST_ID_REUSED' =>
      'Mã đối chiếu tin nhắn bị trùng. Hãy gửi thành tin mới.',
    'NOT_IN_ROOM' || 'NOT_A_MEMBER' => 'Bạn không còn ở trong phòng họp này.',
    'ROOM_CLOSED' => 'Phòng họp đã đóng.',
    'CONNECTION_CLOSED' || 'NETWORK_ERROR' => 'Mất kết nối máy chủ.',
    'TIMEOUT' => 'Máy chủ phản hồi chậm.',
    _ =>
      e.message.isNotEmpty ? e.message : 'Không gửi được tin nhắn (${e.code}).',
  };

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    roomSession?.removeListener(_onRoomSessionChanged);
    _session?.removeListener(_onAccountChanged);
    unawaited(_pushSub?.cancel());
    _pushSub = null;
    _confirmedById.clear();
    _draftsByClientId.clear();
    _draftOrder.clear();
    super.dispose();
  }
}
