import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../api/api_exception.dart';
import '../api/effect_api.dart';
import '../model/effect.dart';

typedef EffectImage = ({Uint8List data, String mime});

final class EffectService {
  EffectService(this.api);
  final EffectApi api;
  final _cache = <String, EffectImage>{};
  final _pending = <String, Future<EffectImage>>{};
  int _epoch = 0;
  void clear() {
    _epoch++;
    _pending.clear();
    _cache.clear();
  }

  Future<EffectImage> load(EffectItem item) {
    if (!item.hasImage) throw const ApiException('INVALID_REQUEST');
    final key = '${item.hash}/${item.bytes}';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return Future.value(hit);
    }
    final epoch = _epoch;
    return _pending.putIfAbsent(
      key,
      () => _download(item, epoch)
          .then((image) {
            if (_epoch == epoch) {
              _cache[key] = image;
              while (_cache.values.fold<int>(0, (n, i) => n + i.data.length) >
                  16 * 1024 * 1024) {
                _cache.remove(_cache.keys.first);
              }
            }
            return image;
          })
          .whenComplete(() {
            if (_epoch == epoch) _pending.remove(key);
          }),
    );
  }

  Future<EffectImage> _download(EffectItem item, int epoch) async {
    const invalid = ApiException('INVALID_EFFECT_IMAGE');
    final bytes = BytesBuilder(copy: false);
    String? mime;
    while (bytes.length < item.bytes) {
      final body = await api.image(item, bytes.length);
      if (_epoch != epoch) throw const ApiException('CANCELLED');
      if (body['data'] is! String ||
          !const {'image/png', 'image/jpeg'}.contains(body['mime']) ||
          (mime != null && mime != body['mime'])) {
        throw invalid;
      }
      mime = body['mime'] as String;
      try {
        final chunk = base64Decode(body['data'] as String);
        if (chunk.isEmpty ||
            chunk.length > 73728 ||
            body['next'] is! int ||
            body['next'] != bytes.length + chunk.length ||
            body['next'] > item.bytes) {
          throw invalid;
        }
        bytes.add(chunk);
      } on FormatException {
        throw invalid;
      }
    }
    final data = bytes.takeBytes();
    if (sha256.convert(data).toString() != item.hash!.toLowerCase()) {
      throw invalid;
    }
    return (data: data, mime: mime!);
  }
}
