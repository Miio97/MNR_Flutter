import 'dart:convert';

/// Only preferences are persisted, never room content or catch-up consent.
final class AssistantSettings {
  bool names = true, sound = true, questions = true, share = true;
  bool speech = false, gesture = false, privacy = false;
  String aliases = '';
  int absence = 10;

  static AssistantSettings decode(String? raw) {
    final s = AssistantSettings();
    if (raw == null) return s;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return s;
      s.names = map['names'] != false;
      s.sound = map['sound'] != false;
      s.questions = map['questions'] != false;
      s.share = map['share'] != false;
      s.speech = map['speech'] == true;
      s.gesture = map['gesture'] == true;
      s.privacy = map['privacy'] == true;
      if (map['absence'] case int n) s.absence = n.clamp(6, 120);
      if (map['aliases'] case String a when a.length <= 180) s.aliases = a;
    } on FormatException {
      return s;
    }
    return s;
  }

  String encode() => jsonEncode({
    'names': names,
    'sound': sound,
    'questions': questions,
    'share': share,
    'speech': speech,
    'gesture': gesture,
    'privacy': privacy,
    'aliases': aliases,
    'absence': absence,
  });
}
