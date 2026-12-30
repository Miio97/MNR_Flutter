import 'api_exception.dart';
import 'signaling_client.dart';

enum FeedbackKind {
  bug('BUG'),
  idea('IDEA'),
  help('HELP');

  const FeedbackKind(this.code);
  final String code;
}

final class FeedbackItem {
  FeedbackItem.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      kind = json['title'] as String,
      detail = json['detail'] as String,
      date = json['date'] as String,
      state = json['state'] as String,
      reply = json['reply'] as String? ?? '',
      hasImage = json['image'] as bool? ?? false;

  final int id;
  final String kind, detail, date, state, reply;
  final bool hasImage;
}

final class FeedbackApi {
  FeedbackApi(this._signal);

  static const maxLength = 1500;
  final SignalGateway _signal;

  Future<({List<FeedbackItem> items, bool more})> history({int? before}) async {
    final body = await _signal.request('MY_FEEDBACK', {
      'before': ?before,
    }, expected: 'APP_RESULT');
    try {
      final items = (body['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(FeedbackItem.fromJson)
          .toList(growable: false);
      // MY_FEEDBACK phân trang giảm dần theo ID. Không lặp lại cùng con trỏ.
      var cursor = before;
      for (final item in items) {
        if (item.id <= 0 || (cursor != null && item.id >= cursor)) {
          throw const ApiException('INVALID_RESPONSE');
        }
        cursor = item.id;
      }
      return (items: items, more: items.isNotEmpty && body['more'] == true);
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  Future<void> send(FeedbackKind kind, String text, {String image = ''}) async {
    final detail = text.trim();
    if (detail.isEmpty || detail.length > maxLength || image.length > 80000) {
      throw const ApiException('VALIDATION_ERROR');
    }
    await _signal.request('FEEDBACK_NEW', {
      'kind': kind.code,
      'detail': detail,
      'image': image,
    }, expected: 'APP_RESULT');
  }
}
