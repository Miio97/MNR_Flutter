import 'dart:async';

import 'api_exception.dart';
import 'signaling_client.dart';

/// Một mục trong hộp thư thông báo từ `INBOX_PAGE`.
final class InboxItem {
  final int id;
  final String kind;
  final String detail;
  final int created;
  final bool read;
  final String? joinCode;
  final int? invitationId;

  const InboxItem({
    required this.id,
    required this.kind,
    required this.detail,
    required this.created,
    required this.read,
    this.joinCode,
    this.invitationId,
  });

  factory InboxItem.fromJson(Map<String, dynamic> json) {
    return InboxItem(
      id: json['id'] as int,
      kind: json['kind'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      created: json['created'] as int? ?? 0,
      read: json['read'] as bool? ?? false,
      joinCode: json['joinCode'] as String?,
      invitationId: json['invitationId'] as int?,
    );
  }
}

/// Trang kết quả trả về từ `INBOX_SYNC` -> `INBOX_PAGE`.
final class InboxPage {
  final List<InboxItem> items;
  final int unread;
  final String? avatarVersion;
  final bool more;

  const InboxPage({
    required this.items,
    required this.unread,
    this.avatarVersion,
    required this.more,
  });

  factory InboxPage.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(InboxItem.fromJson)
        .toList(growable: false);
    final unreadValue = json['unread'];
    return InboxPage(
      items: List.unmodifiable(rawItems),
      unread: unreadValue is int && unreadValue >= 0 ? unreadValue : 0,
      avatarVersion: json['avatarVersion'] as String?,
      more: json['more'] as bool? ?? false,
    );
  }
}

/// Đồng bộ hộp thư và số thông báo chưa đọc qua WSS (`INBOX_SYNC`, `INBOX_CHANGED`).
final class NotificationApi {
  NotificationApi({required this._signal});

  final SignalingClient _signal;

  /// Đồng bộ trang hộp thư đầu tiên hoặc trang trước ID `before`.
  Future<InboxPage> syncInbox({int? before}) async {
    final body = await _signal.request('INBOX_SYNC', <String, dynamic>{
      'before': ?before,
    }, expected: 'INBOX_PAGE');
    try {
      return InboxPage.fromJson(body);
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  /// Lắng nghe sự kiện `INBOX_CHANGED` từ máy chủ.
  StreamSubscription<SignalEvent> onInboxChanged(void Function() onChanged) {
    return _signal.onEvent('INBOX_CHANGED', (_) => onChanged());
  }
}
