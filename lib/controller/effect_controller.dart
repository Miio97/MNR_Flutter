import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/effect_api.dart';
import '../model/effect.dart';
import '../services/effect_service.dart';
import '../services/session_service.dart';
import '../services/storage_service.dart';

final class EffectController extends ChangeNotifier {
  EffectController(SessionService session)
    : this.connect(
        api: EffectApi(session.signal),
        account: () => session.user?.id,
        connected: () => session.signal.connected,
        read: (id) => session.storage.readSetting(id, UserSetting.effects),
        write: (id, value) =>
            session.storage.saveSetting(id, UserSetting.effects, value),
        session: session,
      );
  EffectController.offline()
    : this.connect(
        api: EffectApi.withRequest(
          (_, _) async => throw const ApiException('CONNECTION_CLOSED'),
        ),
        account: () => null,
        connected: () => false,
        read: (_) async => null,
        write: (_, _) async {},
      );
  EffectController.connect({
    required EffectApi api,
    required this.account,
    required this.connected,
    required this.read,
    required this.write,
    this.session,
  }) : service = EffectService(api) {
    session?.addListener(sync);
    _subscription = session?.signal.onEvent(
      'EFFECTS_CHANGED',
      (_) => invalidate(),
    );
    sync();
  }
  final SessionService? session;
  final int? Function() account;
  final bool Function() connected;
  final Future<String?> Function(int) read;
  final Future<void> Function(int, String?) write;
  final EffectService service;
  StreamSubscription<Object?>? _subscription;
  Timer? _timer;
  int? _user, _revision;
  int _query = 0, _epoch = 0, _offset = 0, _edit = 0;
  bool _active = false, _online = false, _disposed = false;
  EffectKind kind = EffectKind.filter;
  String search = '';
  bool loading = false, more = false, saving = false, restoring = false;
  String? error, choiceError;
  String? saveError;
  Future<void> _pendingSave = Future.value();
  int _saveVersion = 0;
  List<EffectItem> items = [];
  final images = <String, EffectImage>{};
  final failed = <String>{};
  Map<EffectKind, EffectItem> applied = {}, draft = {};
  int amount = 100, _savedAmount = 100;
  bool automatic = false, _savedAuto = false;
  bool get dirty =>
      !mapEquals(draft, applied) ||
      amount != _savedAmount ||
      automatic != _savedAuto;
  int get edit => _edit;
  final selectedImages = <String, EffectImage>{};

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void sync() {
    if (_disposed) return;
    final id = account();
    if (_user == id && _online == connected()) return;
    final changed = _user != id;
    _user = id;
    _online = connected();
    _epoch++;
    _query++;
    _timer?.cancel();
    loading = restoring = false;
    if (_online && !changed) {
      items = [];
      images.clear();
      failed.clear();
    }
    if (changed) {
      saving = false;
      kind = EffectKind.filter;
      search = '';
      items = [];
      images.clear();
      failed.clear();
      service.clear();
      applied = {};
      selectedImages.clear();
      _savedAmount = 100;
      _savedAuto = false;
      choiceError = error = saveError = null;
      discard();
    }
    if (_active) activate();
    _notify();
  }

  void activate() {
    if (_disposed) return;
    _active = true;
    if (_user == null || !connected()) {
      error = 'Chưa kết nối máy chủ hiệu ứng.';
      _notify();
      return;
    }
    if (!loading && (items.isEmpty || error != null)) unawaited(fetch());
    if (!restoring && _restoredEpoch != _epoch) unawaited(_restore());
  }

  int _restoredEpoch = -1;
  void invalidate() {
    _epoch++;
    _query++;
    loading = restoring = false;
    service.clear();
    items = [];
    images.clear();
    failed.clear();
    // Keep the current frame configuration until its replacement is ready.
    if (_active) activate();
  }

  Future<void> _restore() async {
    final epoch = _epoch;
    restoring = true;
    choiceError = null;
    _notify();
    try {
      await _pendingSave;
      if (epoch != _epoch) return;
      final text = await read(_user!);
      if (epoch != _epoch) return;
      saveError = null;
      if (text == null) {
        applied = {};
        _savedAmount = 100;
        _savedAuto = false;
        discard();
        _restoredEpoch = epoch;
        return;
      }
      final choice = EffectChoice.fromJson(
        jsonDecode(text) as Map<String, dynamic>,
      );
      final next = <EffectKind, EffectItem>{};
      for (final e in choice.ids.entries) {
        int skip = 0;
        int? revision;
        while (epoch == _epoch) {
          final page = await service.api.page(e.key, '', skip);
          if (epoch != _epoch) return;
          if (revision != null && revision != page.revision) {
            throw const ApiException('STALE_EFFECT');
          }
          revision = page.revision;
          final found = page.items
              .where((i) => i.id == e.value && i.visible)
              .firstOrNull;
          if (found != null) {
            if (found.hasImage) {
              final image = await service.load(found);
              if (epoch != _epoch) return;
              selectedImages[found.hash!] = image;
            }
            next[e.key] = found;
            break;
          }
          if (!page.more) break;
          skip += page.items.length;
        }
      }
      if (epoch != _epoch) return;
      if (choice.ids.containsKey(EffectKind.background) &&
          !next.containsKey(EffectKind.background)) {
        choiceError = 'Hình nền đã bị gỡ. Kiểm tra lại trước khi bật camera.';
      }
      applied = next;
      _savedAmount = choice.amount;
      final trigger = next[EffectKind.sticker]?.options['trigger'];
      _savedAuto = choice.automatic && trigger is String && trigger.isNotEmpty;
      _restoredEpoch = epoch;
      discard();
    } catch (_) {
      if (epoch == _epoch) {
        choiceError = 'Không khôi phục được hiệu ứng. Hãy thử lại.';
      }
    } finally {
      if (epoch == _epoch) {
        restoring = false;
        _notify();
      }
    }
  }

  void changeKind(EffectKind value) {
    kind = value;
    search = '';
    _timer?.cancel();
    unawaited(fetch());
  }

  void find(String text) {
    search = text.length > 45 ? text.substring(0, 45) : text;
    _query++;
    _timer?.cancel();
    items = [];
    loading = true;
    error = null;
    _notify();
    _timer = Timer(const Duration(milliseconds: 320), () => unawaited(fetch()));
  }

  Future<void> fetch({bool append = false, bool restart = true}) async {
    if (_disposed || (append && (loading || !more))) return;
    _timer?.cancel();
    final request = ++_query;
    if (!append) {
      items = [];
      images.clear();
      failed.clear();
      _offset = 0;
      _revision = null;
      more = false;
    }
    error = null;
    loading = true;
    _notify();
    try {
      if (!connected()) throw const ApiException('CONNECTION_CLOSED');
      final page = await service.api.page(kind, search, _offset);
      if (request != _query) return;
      if (_revision != null && _revision != page.revision) {
        await fetch(restart: false);
        return;
      }
      _revision = page.revision;
      _offset += page.items.length;
      more = page.more;
      final rows = page.items.where((i) => i.visible).toList();
      final ids = items.map((i) => i.id).toSet();
      items = [...items, ...rows.where((i) => ids.add(i.id))];
      _notify();
      // Bound WSS concurrency. A page contains at most eight entries.
      for (final item in rows.where((i) => i.hasImage)) {
        if (request != _query) return;
        try {
          final image = await service.load(item);
          if (request != _query) return;
          images[item.hash!] = image;
        } catch (e) {
          if (request != _query) return;
          if (e is ApiException && e.code == 'STALE_EFFECT') rethrow;
          failed.add(item.id);
        }
        _notify();
      }
    } catch (e) {
      if (request != _query) return;
      if (e is ApiException && e.code == 'STALE_EFFECT' && restart) {
        await fetch(restart: false);
        return;
      }
      error = switch (e) {
        ApiException(code: 'EFFECT_SCHEMA_REQUIRED') =>
          'Máy chủ chưa cấu hình danh mục hiệu ứng.',
        ApiException(code: 'CONNECTION_CLOSED') =>
          'Chưa kết nối máy chủ hiệu ứng.',
        _ => 'Không tải được hiệu ứng. Hãy thử lại.',
      };
    } finally {
      if (request == _query) {
        loading = false;
        _notify();
      }
    }
  }

  void choose(EffectItem? item) {
    if (saving || restoring) return;
    if (item == null) {
      draft.remove(kind);
    } else {
      if (item.kind != kind || !item.visible) return;
      if (item.hasImage) {
        final image = images[item.hash];
        if (image == null) return;
        selectedImages[item.hash!] = image;
      }
      draft[kind] = item;
    }
    if (kind == EffectKind.filter) {
      amount = (item?.options['amount'] as num? ?? 100).round().clamp(0, 100);
    }
    if (kind == EffectKind.sticker) automatic = false;
    _changed();
  }

  void setAmount(int value) {
    amount = value.clamp(0, 100);
    _changed();
  }

  void toggleAuto(bool value) {
    automatic = value;
    _changed();
  }

  void reset() {
    draft = {};
    amount = 100;
    automatic = false;
    _changed();
  }

  void discard() {
    draft = {...applied};
    amount = _savedAmount;
    automatic = _savedAuto;
    _changed();
  }

  void _changed() {
    selectedImages.removeWhere(
      (hash, _) =>
          ![...draft.values, ...applied.values].any((i) => i.hash == hash),
    );
    _edit++;
    _notify();
  }

  // In the meeting the published track must follow the tap, even if a
  // previous settings write is still in flight. Only persist the latest edit.
  void applyInMeeting() {
    final user = _user;
    if (_disposed || user == null || saving || restoring) return;
    applied = {...draft};
    _savedAmount = amount;
    _savedAuto = automatic;
    choiceError = saveError = null;
    final version = ++_saveVersion;
    final choice = EffectChoice(
      applied.map((k, v) => MapEntry(k, v.id)),
      amount: amount,
      automatic: automatic,
    );
    final data = applied.isEmpty ? null : jsonEncode(choice.toJson());
    _pendingSave = _pendingSave.then((_) async {
      if (version != _saveVersion) return;
      try {
        await write(user, data);
      } catch (_) {
        if (!_disposed && version == _saveVersion && _user == user) {
          saveError = 'Hiệu ứng đang dùng chỉ có trong phiên này. Không lưu được lựa chọn.';
          _notify();
        }
      }
    });
    _changed();
  }

  Future<bool> apply() async {
    if (_user == null || saving || restoring) return false;
    final epoch = _epoch;
    final choice = EffectChoice(
      draft.map((k, v) => MapEntry(k, v.id)),
      amount: amount,
      automatic: automatic,
    );
    final snapshot = {...draft};
    saving = true;
    choiceError = null;
    _notify();
    try {
      await _pendingSave;
      if (epoch != _epoch) return false;
      await write(_user!, draft.isEmpty ? null : jsonEncode(choice.toJson()));
      if (epoch != _epoch) return false;
      applied = snapshot;
      saveError = null;
      _savedAmount = choice.amount;
      _savedAuto = choice.automatic;
      _changed();
      return true;
    } catch (_) {
      if (epoch == _epoch) choiceError = 'Không lưu được lựa chọn.';
      return false;
    } finally {
      if (!_disposed) {
        saving = false;
        _notify();
      }
    }
  }

  Map<String, dynamic> recipe({bool preview = false}) {
    final current = preview ? draft : applied;
    return {
      'amount': preview ? amount : _savedAmount,
      'auto': preview ? automatic : _savedAuto,
      for (final e in current.entries)
        e.key.code: {
          'id': e.value.id,
          'options': e.value.options,
          if (selectedImages[e.value.hash] case final image?) 'src': image.data,
        },
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _query++;
    _timer?.cancel();
    _subscription?.cancel();
    session?.removeListener(sync);
    service.clear();
    super.dispose();
  }
}
