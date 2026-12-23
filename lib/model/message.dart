/// Tin của RoomChatStore. roomId nằm ở phong bì WSS, không nằm trong tin.
final class Message {
  final int id;
  final int userId;
  final String displayName;
  final String content;
  final DateTime sentAt;
  // Có trong CHAT_MESSAGE, có thể vắng trong CHAT_HISTORY_RESULT.
  final String? clientMessageId;

  const Message({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.content,
    required this.sentAt,
    this.clientMessageId,
  });

  factory Message.fromJson(Map<String, dynamic> json) => Message(
    id: json['id'] as int,
    userId: json['userId'] as int,
    displayName: json['displayName'] as String,
    content: json['content'] as String,
    sentAt: DateTime.parse(json['sentAt'] as String).toUtc(),
    clientMessageId: json['clientMessageId'] as String?,
  );

  static List<Message> history(Map<String, dynamic> body) => List.unmodifiable(
    (body['messages'] as List).cast<Map<String, dynamic>>().map(
      Message.fromJson,
    ),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'displayName': displayName,
    'content': content,
    'sentAt': sentAt.toUtc().toIso8601String(),
    'clientMessageId': ?clientMessageId,
  };
}

/// CHAT_SEND chỉ gửi nội dung và mã đối chiếu. Server cấp id, thời gian và danh tính.
final class ChatSend {
  final String clientMessageId;
  final String content;

  const ChatSend({required this.clientMessageId, required this.content});

  Map<String, dynamic> toJson() => {
    'clientMessageId': clientMessageId,
    'content': content,
  };
}

/// CHAT_SENT và các mục trong CHAT_STATUS_RESULT.messages không chứa nội dung.
final class ChatAck {
  final int id;
  final String clientMessageId;
  final DateTime sentAt;

  ChatAck.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      clientMessageId = json['clientMessageId'] as String,
      sentAt = DateTime.parse(json['sentAt'] as String).toUtc() {
    if (json['ok'] != true) {
      throw const FormatException('Invalid chat acknowledgement');
    }
  }

  static List<ChatAck> status(Map<String, dynamic> body) => List.unmodifiable(
    (body['messages'] as List).cast<Map<String, dynamic>>().map(
      ChatAck.fromJson,
    ),
  );

  Map<String, dynamic> toJson() => {
    'ok': true,
    'id': id,
    'clientMessageId': clientMessageId,
    'sentAt': sentAt.toUtc().toIso8601String(),
  };
}
