import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../config.dart';
import 'permission_service.dart';
import 'effect_service.dart';

typedef CameraMessage = Map<String, dynamic>;

/// Serve only the bundled renderer and its workers. No files or signaling
/// credentials are exposed over HTTP. Each surface has its own origin.
final class CameraAssets {
  HttpServer? _server;
  final _key = newId();
  final images = <String, EffectImage>{};
  Future<Uri> open() async {
    final server = _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final entry = Uri.parse('http://127.0.0.1:${server.port}/$_key/index.html');
    server.listen((request) async {
      final path = request.uri.pathSegments;
      final response = request.response;
      try {
        if (request.method != 'GET' ||
            request.headers.host != entry.host ||
            path.length < 2 ||
            path.first != _key ||
            path
                .skip(1)
                .any(
                  (s) => !RegExp(r'^[a-zA-Z0-9_-]+(?:\.[a-z]+)?$').hasMatch(s),
                )) {
          response.statusCode = 404;
          return;
        }
        final file = path.skip(1).join('/');
        if (file.startsWith('image/')) {
          final image = images[file.substring(6)];
          if (image == null) {
            response.statusCode = 404;
            return;
          }
          response.headers.set('Cache-Control', 'no-store');
          response.headers.contentType = ContentType.parse(image.mime);
          response.add(image.data);
          return;
        }
        final bytes = await rootBundle.load('assets/effects/$file');
        response.headers.set('Cache-Control', 'no-store');
        response.headers.set(
          'Content-Security-Policy',
          "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; img-src 'self' data:; style-src 'unsafe-inline'; worker-src 'self'; frame-ancestors 'none'",
        );
        response.headers.contentType = switch (file.split('.').last) {
          'html' => ContentType.html,
          'js' || 'mjs' => ContentType('text', 'javascript'),
          'wasm' => ContentType('application', 'wasm'),
          _ => ContentType.binary,
        };
        response.add(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } catch (_) {
        response.statusCode = 404;
      } finally {
        try {
          await response.close();
        } catch (_) {
          /* renderer closed */
        }
      }
    });
    return entry;
  }

  void close() {
    images.clear();
    _server?.close(force: true);
  }
}

class CameraService {
  CameraService(this.onMessage);
  final void Function(CameraMessage) onMessage;
  final _assets = CameraAssets();
  WebViewController? view;
  bool ready = false, _closed = false, _requested = false;
  Timer? _timeout;
  Future<void> open() async {
    final entry = await _assets.open();
    if (_closed) {
      _assets.close();
      return;
    }
    final PlatformWebViewControllerCreationParams params = Platform.isIOS
        ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const {},
          )
        : const PlatformWebViewControllerCreationParams();
    final controller = WebViewController.fromPlatformCreationParams(
      params,
      onPermissionRequest: (r) async {
        if (!_closed &&
            _requested &&
            r.types.length == 1 &&
            r.types.contains(WebViewPermissionResourceType.camera)) {
          await r.grant();
        } else {
          await r.deny();
        }
      },
    );
    if (controller.platform case final AndroidWebViewController android) {
      await android.setMediaPlaybackRequiresUserGesture(false);
    }
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) => r.url == entry.toString()
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ),
    );
    await controller.addJavaScriptChannel(
      'Mobile',
      onMessageReceived: (m) {
        if (_closed) return;
        final body = jsonDecode(m.message) as CameraMessage;
        if (body['event'] == 'ready') {
          ready = true;
          _timeout?.cancel();
        }
        onMessage(body);
      },
    );
    if (_closed) return;
    view = controller;
    _timeout = Timer(
      const Duration(seconds: 15),
      () => onMessage({'event': 'error', 'code': 'ENGINE'}),
    );
    await controller.loadRequest(entry);
  }

  void resetImages() => _assets.images.clear();
  String imageUrl(String hash, EffectImage image) {
    _assets.images[hash] = image;
    return 'image/$hash';
  }

  Future<void> start(bool front) async {
    _requested = true;
    if (!await PermissionService.camera()) {
      if (!_closed && _requested) {
        onMessage({'event': 'error', 'code': 'DENIED'});
      }
      return;
    }
    if (!_closed && _requested) await send('start', front);
  }

  Future<void> send(String op, [Object? data]) async {
    if (op == 'stop' || op == 'reset') _requested = false;
    if (!ready || _closed) return;
    try {
      final message = jsonEncode({'op': op, 'data': data});
      await view!.runJavaScript('window.command($message);');
    } on PlatformException {
      if (!_closed && op != 'stop' && op != 'reset') {
        onMessage({'event': 'error', 'code': 'ENGINE'});
      }
    }
  }

  void dispose() {
    _timeout?.cancel();
    unawaited(send('reset'));
    _closed = true;
    _assets.close();
  }
}
