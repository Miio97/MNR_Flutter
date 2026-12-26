import 'dart:async';

import '../model/message.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Giao tiếp trò chuyện trong phòng qua WSS (`CHAT_SEND`, `CHAT_MESSAGE`,
/// `CHAT_HISTORY`, `CHAT_STATUS`). Không dùng HTTP POST riêng cho chat.
final class ChatApi {
  ChatApi({required this._signal});

  static const int defaultHistoryLimit = 50;
  static const int maxStatusBatch = 8;

  final SignalGateway _signal;

  /// Tải một trang lịch sử tin nhắn theo thứ tự từ cũ đến mới (`CHAT_HISTORY`).
  /// Khi phân trang cũ hơn, truyền [beforeId] là ID nhỏ nhất đã nhận (không bao gồm chính nó).
  Future<List<Message>> fetchHistory({
    required String roomId,
    int limit = defaultHistoryLimit,
    int? beforeId,
  }) async {
    final clamped = limit.clamp(1, 100);
    final body = await _signal.request(
      'CHAT_HISTORY',
      <String, dynamic>{
        'limit': clamped,
        'beforeId': ?beforeId,
      },
      roomId: roomId,
      expected: 'CHAT_HISTORY_RESULT',
    );
    return _parse(() => Message.history(body));
  }

  /// Gửi một tin nhắn mới (`CHAT_SEND` -> `CHAT_SENT`).
  /// Giữ nguyên `send.clientMessageId` khi thử lại cùng một ý định gửi tin.
  Future<ChatAck> sendMessage({
    required String roomId,
    required ChatSend send,
  }) async {
    final body = await _signal.request(
      'CHAT_SEND',
      send.toJson(),
      roomId: roomId,
      expected: 'CHAT_SENT',
    );
    return _parse(() => ChatAck.fromJson(body));
  }

  /// Kiểm tra biên nhận của tối đa 8 `clientMessageId` mỗi lượt (`CHAT_STATUS`).
  /// Nếu truyền nhiều hơn 8 mã, hàm tự chia lô tuần tự.
  Future<List<ChatAck>> checkStatus({
    required String roomId,
    required List<String> clientMessageIds,
  }) async {
    if (clientMessageIds.isEmpty) return const [];
    final results = <ChatAck>[];
    for (int i = 0; i < clientMessageIds.length; i += maxStatusBatch) {
      final end = (i + maxStatusBatch < clientMessageIds.length)
          ? i + maxStatusBatch
          : clientMessageIds.length;
      final batch = clientMessageIds.sublist(i, end);
      final body = await _signal.request(
        'CHAT_STATUS',
        {'clientMessageIds': batch},
        roomId: roomId,
        expected: 'CHAT_STATUS_RESULT',
      );
      results.addAll(_parse(() => ChatAck.status(body)));
    }
    return List.unmodifiable(results);
  }

  /// Lắng nghe tin nhắn đẩy `CHAT_MESSAGE` của đúng [roomId].
  /// Lưu ý: push của chính người gửi có thể tới trước `CHAT_SENT` ACK.
  StreamSubscription<SignalEvent> onMessage(
    String roomId,
    void Function(Message message) onReceived, {
    void Function(Object error)? onParseError,
  }) {
    return _signal.onEvent(
      'CHAT_MESSAGE',
      (event) {
        try {
          onReceived(Message.fromJson(event.body));
        } catch (e) {
          onParseError?.call(e);
        }
      },
      roomId: roomId,
    );
  }

  static T _parse<T>(T Function() parser) {
    try {
      return parser();
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
