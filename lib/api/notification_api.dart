import 'dart:async';

import 'api_exception.dart';
import 'signaling_client.dart';

/// Kết quả gửi lời mời thành viên trong phòng (`INVITATIONS_SENT`).
final class InviteResult {
  final int sent;
  final int skipped;

  const InviteResult({required this.sent, required this.skipped});

  factory InviteResult.fromJson(Map<String, dynamic> json) {
    final sent = json['sent'];
    final skipped = json['skipped'];
    if (sent is! int || skipped is! int) {
      throw const FormatException('Invalid INVITATIONS_SENT payload');
    }
    return InviteResult(sent: sent, skipped: skipped);
  }
}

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

/// Đồng bộ hộp thư và gửi lời mời thành viên qua WSS
/// (`INBOX_SYNC`, `INBOX_CHANGED`, `INVITE_MEMBERS`).
final class NotificationApi {
  NotificationApi({required this._signal});

  final SignalGateway _signal;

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

  /// Host trong đúng [roomId] gửi chuỗi email để server phát thông báo trong ứng dụng.
  /// `emails` dài tối đa 8192 ký tự, phân cách bằng dấu phẩy, chấm phẩy hoặc khoảng trắng.
  Future<InviteResult> inviteMembers({
    required String roomId,
    required String emails,
  }) async {
    final trimmed = emails.trim();
    if (trimmed.isEmpty || trimmed.length > 8192) {
      throw const ApiException('VALIDATION_ERROR');
    }
    final body = await _signal.request(
      'INVITE_MEMBERS',
      {'emails': trimmed},
      roomId: roomId,
      expected: 'INVITATIONS_SENT',
    );
    try {
      return InviteResult.fromJson(body);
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
