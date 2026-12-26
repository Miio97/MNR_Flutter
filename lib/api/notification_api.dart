import 'dart:async';

import '../config.dart';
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

/// 5 loại thông báo chuẩn của hệ thống Mini Meeting Room.
enum NotificationKind {
  invitation('INVITATION', 'Lời mời'),
  reminder('REMINDER', 'Nhắc lịch'),
  booking('BOOKING', 'Đặt lịch'),
  security('SECURITY', 'Bảo mật'),
  support('SUPPORT', 'Hỗ trợ');

  final String code;
  final String label;

  const NotificationKind(this.code, this.label);

  static NotificationKind parse(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    return switch (normalized) {
      'INVITATION' || 'INVITE' || 'ROOM_INVITATION' => invitation,
      'REMINDER' || 'SCHEDULE_REMINDER' => reminder,
      'BOOKING' ||
      'SCHEDULE' ||
      'SCHEDULE_BOOKED' ||
      'SCHEDULE_EDITED' ||
      'SCHEDULE_CANCELLED' => booking,
      'SECURITY' || 'AUTH' || 'ACCOUNT' => security,
      'SUPPORT' || 'FEEDBACK' || 'SYSTEM' => support,
      _ => support,
    };
  }
}

/// Một mục trong hộp thư thông báo từ `INBOX_PAGE` (hoặc thẻ nhắc 10 phút ghép cục bộ).
final class InboxItem {
  final int id;
  final String kind;
  final String detail;
  final int created;
  final bool read;
  final String? joinCode;
  final String? invitationId;

  /// `true` khi thẻ nhắc 10 phút được ghép cục bộ từ `ScheduleController` (chưa có ID server).
  final bool isLocalReminder;

  /// Mốc bắt đầu UTC (nếu có) phục vụ đếm ngược / kiểm tra đang diễn ra.
  final DateTime? scheduledStartUtc;

  const InboxItem({
    required this.id,
    required this.kind,
    required this.detail,
    required this.created,
    required this.read,
    this.joinCode,
    this.invitationId,
    this.isLocalReminder = false,
    this.scheduledStartUtc,
  });

  NotificationKind get category => NotificationKind.parse(kind);

  DateTime get createdAtUtc =>
      DateTime.fromMillisecondsSinceEpoch(created, isUtc: true);

  /// Nhận diện thông báo lịch họp đã thay đổi thời gian để gắn nhãn `Đã cập nhật lịch`.
  bool get isScheduleRescheduled {
    if (category != NotificationKind.reminder &&
        category != NotificationKind.booking) {
      return false;
    }
    final lower = detail.toLowerCase();
    return lower.contains('thay đổi') ||
        lower.contains('đổi lịch') ||
        lower.contains('đổi giờ') ||
        lower.contains('dời sang') ||
        lower.contains('dời lịch') ||
        lower.contains('cập nhật lịch') ||
        lower.contains('chỉnh sửa') ||
        lower.contains('resched') ||
        lower.contains('updated') ||
        lower.contains('edited');
  }

  String get defaultTitle => switch (category) {
    NotificationKind.invitation => 'Lời mời tham gia cuộc họp',
    NotificationKind.reminder =>
      isScheduleRescheduled
          ? 'Lịch họp đã thay đổi thời gian'
          : 'Nhắc lịch cuộc họp sắp bắt đầu',
    NotificationKind.booking =>
      isScheduleRescheduled
          ? 'Lịch họp đã thay đổi thời gian'
          : 'Cập nhật đặt lịch họp',
    NotificationKind.security => 'Thông báo bảo mật tài khoản',
    NotificationKind.support => 'Phản hồi từ hỗ trợ hệ thống',
  };

  InboxItem copyWith({
    bool? read,
    String? detail,
    DateTime? scheduledStartUtc,
  }) {
    return InboxItem(
      id: id,
      kind: kind,
      detail: detail ?? this.detail,
      created: created,
      read: read ?? this.read,
      joinCode: joinCode,
      invitationId: invitationId,
      isLocalReminder: isLocalReminder,
      scheduledStartUtc: scheduledStartUtc ?? this.scheduledStartUtc,
    );
  }

  factory InboxItem.fromJson(Map<String, dynamic> json) {
    return InboxItem(
      id: json['id'] as int,
      kind: json['kind'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      created: json['created'] as int? ?? 0,
      read: json['read'] as bool? ?? false,
      joinCode: json['joinCode'] as String?,
      invitationId: json['invitationId'] as String?,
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

/// Đồng bộ hộp thư, đánh dấu đã đọc và xóa thông báo qua WSS (`docs/api/notification.md`).
class NotificationApi {
  NotificationApi({required this._signal});

  final SignalGateway _signal;

  /// Đồng bộ trang hộp thư đầu tiên hoặc trang trước ID `before` (tối đa 20 mục/trang).
  Future<InboxPage> syncInbox({int? before}) async {
    final body = await _signal.request('INBOX_SYNC', <String, dynamic>{
      'before': ?before,
    }, expected: 'INBOX_PAGE');
    return _parse(() => InboxPage.fromJson(body));
  }

  /// Đánh dấu đã đọc 1 thông báo (`id`) hoặc toàn bộ (`all: true`) qua `INBOX_READ`.
  Future<void> markRead({int? id, bool all = false}) async {
    if (!all && (id == null || id <= 0)) {
      throw const ApiException('INVALID_REQUEST');
    }
    await _signal.request(
      'INBOX_READ',
      all ? const {'all': true} : {'id': id},
      id: newId(),
      expected: 'INBOX_UPDATED',
    );
  }

  /// Xóa 1 thông báo (`id`) hoặc toàn bộ (`all: true`) qua `INBOX_DELETE`.
  Future<void> deleteNotification({int? id, bool all = false}) async {
    if (!all && (id == null || id <= 0)) {
      throw const ApiException('INVALID_REQUEST');
    }
    await _signal.request(
      'INBOX_DELETE',
      all ? const {'all': true} : {'id': id},
      id: newId(),
      expected: 'INBOX_UPDATED',
    );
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

  /// Lắng nghe sự kiện đẩy `INBOX_CHANGED` từ máy chủ.
  StreamSubscription<SignalEvent> onInboxChanged(void Function() onChanged) {
    return _signal.onEvent('INBOX_CHANGED', (_) => onChanged());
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
