enum EffectKind {
  filter('FILTER', 'Bộ lọc'),
  background('BACKGROUND', 'Hình nền'),
  sticker('STICKER', 'Nhãn dán');

  const EffectKind(this.code, this.label);
  final String code, label;
}

final class EffectItem {
  EffectItem.fromJson(this.kind, Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      visible = json['visible'] as bool,
      options = Map.unmodifiable(json['options'] as Map<String, dynamic>),
      width = json['width'] as int,
      height = json['height'] as int,
      bytes = json['bytes'] as int,
      hash = json['hash'] as String?,
      fields = Map.unmodifiable(json) {
    if (id.isEmpty ||
        id.length > 40 ||
        name.trim().isEmpty ||
        (options['amount'] != null && options['amount'] is! num) ||
        (options['trigger'] != null && options['trigger'] is! String) ||
        bytes < 0 ||
        bytes > 4194304 ||
        width < 0 ||
        height < 0 ||
        (bytes > 0 &&
            (width == 0 ||
                height == 0 ||
                !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash ?? '')))) {
      throw const FormatException('Invalid effect');
    }
  }
  final EffectKind kind;
  final String id, name;
  final bool visible;
  final int width, height, bytes;
  final String? hash;
  final Map<String, dynamic> options, fields;
  bool get hasImage => bytes > 0 && hash != null;
}

final class EffectPage {
  EffectPage.fromJson(EffectKind kind, Map<String, dynamic> body)
    : revision = body['revision'] as int,
      chunkBytes = body['chunkBytes'] as int,
      more = body['more'] as bool? ?? false,
      items = [
        for (final row in body['items'] as List)
          EffectItem.fromJson(kind, row as Map<String, dynamic>),
      ] {
    if (items.length > 8 ||
        (items.isEmpty && more) ||
        chunkBytes < 1 ||
        chunkBytes > 73728) {
      throw const FormatException('Invalid page');
    }
  }
  final int revision, chunkBytes;
  final bool more;
  final List<EffectItem> items;
}

/// Only published IDs and local adjustments are persisted.
final class EffectChoice {
  const EffectChoice(this.ids, {this.amount = 100, this.automatic = false});
  final Map<EffectKind, String> ids;
  final int amount;
  final bool automatic;
  factory EffectChoice.fromJson(Map<String, dynamic> json) => EffectChoice(
    {
      for (final kind in EffectKind.values)
        if (json[kind.code] is String) kind: json[kind.code] as String,
    },
    amount: (json['amount'] as int? ?? 100).clamp(0, 100),
    automatic: json['auto'] == true,
  );
  Map<String, dynamic> toJson() => {
    for (final e in ids.entries) e.key.code: e.value,
    'amount': amount,
    'auto': automatic,
  };
}
