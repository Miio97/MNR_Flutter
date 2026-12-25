import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// Kết quả kiểm tra hoặc xin quyền phần cứng (Camera / Micro).
enum DevicePermissionResult { granted, denied, permanentlyDenied }

/// Giao diện trừu tượng hóa xin quyền hệ điều hành để dễ kiểm thử đơn vị.
abstract interface class PermissionGateway {
  Future<DevicePermissionResult> ensureCamera();
  Future<DevicePermissionResult> ensureMicrophone();
  Future<DevicePermissionResult> ensureBluetoothConnect();
  Future<bool> openSettings();
}

final class _SystemPermissionGateway implements PermissionGateway {
  const _SystemPermissionGateway();

  Future<DevicePermissionResult> _ensure(ph.Permission permission) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return DevicePermissionResult.granted;
    }
    try {
      final current = await permission.status;
      if (current.isGranted || current.isLimited) {
        return DevicePermissionResult.granted;
      }
      final requested = await permission.request();
      if (requested.isGranted || requested.isLimited) {
        return DevicePermissionResult.granted;
      }
      if (requested.isPermanentlyDenied || requested.isRestricted) {
        return DevicePermissionResult.permanentlyDenied;
      }
      return DevicePermissionResult.denied;
    } on PlatformException {
      return DevicePermissionResult.denied;
    } on MissingPluginException {
      return DevicePermissionResult.denied;
    }
  }

  @override
  Future<DevicePermissionResult> ensureCamera() =>
      _ensure(ph.Permission.camera);

  @override
  Future<DevicePermissionResult> ensureMicrophone() =>
      _ensure(ph.Permission.microphone);

  @override
  Future<DevicePermissionResult> ensureBluetoothConnect() => Platform.isAndroid
      ? _ensure(ph.Permission.bluetoothConnect)
      : Future.value(DevicePermissionResult.granted);

  @override
  Future<bool> openSettings() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }
    try {
      return await ph.openAppSettings();
    } on MissingPluginException {
      return false;
    }
  }
}

/// Kiểm tra và xin quyền hệ điều hành khi người dùng bấm bật Camera hoặc Micro.
/// Nếu đã được cấp từ lần trước thì trả về `granted` ngay không hỏi lại.
final class PermissionService {
  PermissionService({PermissionGateway? gateway})
    : _gateway = gateway ?? const _SystemPermissionGateway();

  final PermissionGateway _gateway;

  Future<DevicePermissionResult> requestCamera() => _gateway.ensureCamera();

  Future<DevicePermissionResult> requestMicrophone() =>
      _gateway.ensureMicrophone();

  Future<DevicePermissionResult> requestBluetoothConnect() =>
      _gateway.ensureBluetoothConnect();

  Future<bool> openAppSettings() => _gateway.openSettings();
}
