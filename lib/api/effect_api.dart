import 'api_exception.dart';
import 'signaling_client.dart';
import '../model/effect.dart';

typedef EffectRequest = Future<Map<String, dynamic>> Function(
  String,
  Map<String, dynamic>,
);

final class EffectApi {
  EffectApi(SignalingClient signal)
    : this.withRequest(
        (type, body) => signal.request(type, body, expected: 'APP_RESULT'),
        defaults: () => signal.capabilities?['effectCatalog'],
      );
  EffectApi.withRequest(this._request, {this.defaults});
  final EffectRequest _request;
  final Object? Function()? defaults;
  final _unpublished = <EffectKind>{};

  Future<EffectPage> page(EffectKind kind, String search, int offset) async {
    if (offset < 0 || search.length > 45) {
      throw const ApiException('INVALID_REQUEST');
    }
    final body = await _request('EFFECT_PAGE', {
      'kind': kind.code,
      'search': search,
      // Unpublished catalogs have no rows past offset zero. Recheck the
      // release before slicing another page of the WELCOME presets.
      'offset': _unpublished.contains(kind) ? 0 : offset,
    });
    try {
      final result = EffectPage.fromJson(kind, body);
      if (result.revision != 0 || result.items.isNotEmpty) {
        _unpublished.remove(kind);
        return result;
      }
      final catalog = defaults?.call();
      if (catalog is! Map || catalog['version'] != 1) return result;
      final key = switch (kind) {
        EffectKind.filter => 'filters',
        EffectKind.sticker => 'stickers',
        EffectKind.background => 'backgrounds',
      };
      final presets = catalog[key];
      if (presets is! List) return result;
      _unpublished.add(kind);
      final query = search.trim().toLowerCase();
      final matches = <Map<String, dynamic>>[];
      for (final preset in presets.whereType<Map<String, dynamic>>()) {
        final id = preset['id'] ?? preset['art'];
        final name = preset['name'];
        if (id is! String ||
            name is! String ||
            preset['visible'] == false ||
            !name.toLowerCase().contains(query)) {
          continue;
        }
        matches.add({
          'id': id,
          'name': name,
          'options': preset,
          'visible': true,
          'width': 0,
          'height': 0,
          'bytes': 0,
        });
      }
      return EffectPage.fromJson(kind, {
        ...body,
        'items': matches.skip(offset).take(8).toList(),
        'more': matches.length > offset + 8,
      });
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    }
  }

  Future<Map<String, dynamic>> image(EffectItem item, int offset) {
    if (!item.hasImage || offset < 0 || offset >= item.bytes) {
      throw const ApiException('INVALID_REQUEST');
    }
    return _request('EFFECT_IMAGE', {
      'kind': item.kind.code,
      'id': item.id,
      'hash': item.hash,
      'offset': offset,
    });
  }
}
