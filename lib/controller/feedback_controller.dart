import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/feedback_api.dart';
import '../api/signaling_client.dart';
import '../services/session_service.dart';

/// Mỗi màn hình phản hồi chỉ thuộc tài khoản đã mở màn hình đó.
final class FeedbackController extends ChangeNotifier {
  FeedbackController({required SessionService session, SignalGateway? signal})
    : _session = session,
      _owner = session.user?.id,
      _signal = signal ?? session.signal,
      _api = FeedbackApi(signal ?? session.signal) {
    session.addListener(_checkOwner);
  }

  final SessionService _session;
  final int? _owner;
  final SignalGateway _signal;
  final FeedbackApi _api;
  bool _closed = false;
  int _revision = 0;
  List<FeedbackItem> _items = const [];
  bool _loading = false, _more = false, _sending = false;
  ApiException? _loadError;

  bool get active => !_closed && _owner != null && _session.user?.id == _owner;
  List<FeedbackItem> get items => _items;
  bool get loading => _loading;
  bool get more => _more;
  bool get sending => _sending;
  ApiException? get loadError => _loadError;

  void _checkOwner() {
    if (_closed || active) return;
    _closed = true;
    _items = const [];
    notifyListeners();
  }

  Future<void> _connect() async {
    if (active && !_signal.connected) await _session.connectSignal();
    if (!active) throw const ApiException('SESSION_INVALID');
    if (!_signal.connected) {
      throw _session.lastError ?? const ApiException('CONNECTION_CLOSED');
    }
  }

  Future<void> refresh({bool append = false}) async {
    if (!active || _sending || (append && (!_more || _loading))) return;
    final revision = ++_revision;
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      await _connect();
      if (!active || revision != _revision) return;
      final page = await _api.history(before: append ? _items.last.id : null);
      if (!active || revision != _revision) return;
      _items = List.unmodifiable([if (append) ..._items, ...page.items]);
      _more = page.more;
    } catch (error) {
      if (active && revision == _revision) {
        _loadError = ApiException.transport(error);
      }
    } finally {
      if (active && revision == _revision) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> send(FeedbackKind kind, String text, {String image = ''}) async {
    if (_sending) throw const ApiException('SERVER_BUSY');
    if (!active) throw const ApiException('SESSION_INVALID');
    _sending = true;
    notifyListeners();
    try {
      await _connect();
      if (!active) throw const ApiException('SESSION_INVALID');
      await _api.send(kind, text, image: image);
    } catch (error) {
      throw ApiException.transport(error);
    } finally {
      _sending = false;
      if (active) notifyListeners();
    }
    // Đã nhận APP_RESULT. Lỗi tải lịch sử không được dẫn đến gửi lại.
    unawaited(refresh());
  }

  @override
  void dispose() {
    _closed = true;
    _session.removeListener(_checkOwner);
    super.dispose();
  }
}
