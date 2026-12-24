import 'dart:io';

import 'package:flutter/services.dart';

abstract final class PermissionService {
  // WKWebView asks iOS for camera permission on getUserMedia.
  static Future<bool> camera() async =>
      Platform.isIOS ||
      (Platform.isAndroid &&
          await const MethodChannel('mmr/camera')
                  .invokeMethod<bool>('request') ==
              true);
}
