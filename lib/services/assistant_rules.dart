import '../model/message.dart';

abstract final class AssistantRules {
  static final _marks = RegExp(r'[\u0300-\u036f]');
  static final _words = RegExp('[^a-z0-9]+');
  static final _url = RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false);
  static const _letters = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  static final _fold = {
    for (final e in _letters.entries)
      for (final c in e.value.split('')) c: e.key,
  };

  static String normalize(String input) => input
      .toLowerCase()
      .replaceAll(_marks, '')
      .split('')
      .map((c) => _fold[c] ?? c)
      .join()
      .replaceAll(_words, ' ')
      .trim();

  static Set<String> names(String aliases) => aliases
      .split(RegExp('[,;]'))
      .map(normalize)
      .where((a) => a.length >= 2)
      .toSet();

  static bool mentioned(
    String text,
    Set<String> aliases, {
    bool speech = false,
  }) {
    final t = normalize(text.replaceAll(_url, ' '));
    if (!speech) return aliases.any((a) => ' $t '.contains(' $a '));
    // Require a vocative for short or ambiguous ASR results (Minh / mình).
    final words = t.split(' ');
    const similar = {
      'hieu': 'hiu',
      'khoa': 'kha',
      'trung': 'chung',
      'dung': 'giung',
      'son': 'xon',
      'hoang': 'hoan',
      'quynh': 'quyn',
    };
    for (final a in aliases) {
      if (a.contains(' ') && ' $t '.contains(' $a ')) return true;
      if (a.length >= 5 && words.contains(a)) return true;
      for (int i = 0; i < words.length; i++) {
        final w = words[i];
        final before = words.take(i).join(' ');
        final after = words.skip(i + 1).join(' ');
        final cue =
            RegExp(r'(^| )moi( ban| anh| chi| em| thay| co)?$')
                .hasMatch(before) ||
            RegExp(
              r'^(oi|bat mic|mo mic|phat bieu|tra loi|gui lai|trinh bay)( |$)',
            ).hasMatch(after);
        if (!cue) continue;
        final short = a.split(' ').last;
        if (w == short && !(w == 'minh' && after.startsWith('mo mic')) ||
            w == similar[short] ||
            (i > 0 && words[i - 1] + w == a)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool question(String text) {
    final plain = text.replaceAll(_url, ' ');
    if (plain.contains('?') || plain.contains('？')) return true;
    return RegExp(
      r'(^| )(cho (minh|em|toi) hoi|tai sao|vi sao|lam sao|bao gio|khi nao|ai biet|co ai|o dau|duoc khong)( |$)| (khong|chua|the nao|bao nhieu|la gi|nao nhi|la ai)( a| vay| nhi)?$',
    ).hasMatch(normalize(plain));
  }

  static bool share(String text, {required bool own}) {
    final s = normalize(text.replaceAll(_url, ' '))
        .replaceAll(RegExp(r'\bmang? hinh?\b'), 'man hinh');
    if (RegExp(
      r'\b(dung (bat |nhin |chia se|share)|ngung|khong can|khong nen|tat (chia se|share)|thay roi|da thay|khong (chia se|share))\b',
    ).hasMatch(s)) {
      return false;
    }
    if (own) {
      return !RegExp(r'\b(chua|khong) thay\b').hasMatch(s) &&
          RegExp(
            r'\b(nhin (len|vao) man hinh|(thay|xem duoc) man hinh( cua (minh|toi))? (khong|chua)|(minh|toi|em|thay|co) (se )?(chia se|share) (man hinh|screen))\b',
          ).hasMatch(s);
    }
    if (RegExp(r'\b(da|dang|se|vua) (bat )?(chia se|share)\b').hasMatch(s)) {
      return false;
    }
    return RegExp(
      r'\b((chua|khong) (nhin )?(thay|xem) (duoc )?man hinh|(chua |ban )?bat (chia se|share)|chua share|(chia se|share)( man hinh| screen)? (di|giup|nhe))\b',
    ).hasMatch(s);
  }
}

class QuestionInbox {
  final _seen = <int>{};
  final items = <Message>[];
  int? hiddenUntil;
  bool hidden(int ms) => hiddenUntil != null && ms < hiddenUntil!;
  bool first(int id) {
    if (!_seen.add(id)) return false;
    if (_seen.length > 1024) _seen.remove(_seen.first);
    return true;
  }

  void add(Message m) {
    if (items.length == 50) items.removeAt(0);
    items.add(m);
  }

  void clear() {
    items.clear();
    _seen.clear();
    hiddenUntil = null;
  }
}

/// Durations only advance on fresh samples, never on a wall-clock timer.
class VisionRules {
  int? _absent, _palm, _away, _last;
  int? remaining;
  bool owned = false, blocked = false, pending = false;
  void keep() {
    _absent = null;
    remaining = null;
  }

  void resetSamples() {
    keep();
    _palm = _away = _last = null;
  }

  void manual() {
    owned = pending = false;
    blocked = true;
    _palm = _away = null;
  }

  void confirmed(bool raised) {
    if (raised && pending) {
      owned = true;
      pending = false;
    }
    if (!raised) manual();
  }

  ({bool stop, bool? hand}) sample(
    int ms, {
    required bool face,
    required double palm,
    required int seconds,
    required bool raised,
    required bool gestures,
    required bool privacy,
  }) {
    if (_last != null && ms <= _last!) return (stop: false, hand: null);
    if (_last != null && ms - _last! > 1000) resetSamples();
    _last = ms;
    var stop = false;
    if (!privacy || face) {
      keep();
    } else {
      _absent ??= ms;
      final left = seconds - ((ms - _absent!) ~/ 1000);
      remaining = left <= 5 ? left : null;
      if (left <= 0) {
        stop = true;
        keep();
      }
    }
    bool? hand;
    if (!gestures) {
      _palm = _away = null;
    } else if (palm >= .65) {
      _away = null;
      _palm ??= ms;
      if (!blocked && !raised && !pending && ms - _palm! >= 1000) {
        pending = true;
        hand = true;
      }
    } else {
      _palm = null;
      _away ??= ms;
      if (ms - _away! >= 500) blocked = false;
      if (raised && owned && ms - _away! >= 5000) {
        owned = false;
        hand = false;
      }
    }
    return (stop: stop, hand: hand);
  }
}
