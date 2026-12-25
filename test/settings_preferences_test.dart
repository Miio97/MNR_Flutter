import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/effect_controller.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/controller/settings_controller.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/services/storage_service.dart';

AuthResponse _account(int id) => AuthResponse.fromJson({
  'success': true,
  'code': 'OK',
  'user': {'id': id, 'username': 'demo$id', 'displayName': 'Demo $id'},
  'token': '$id' * 43,
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
});

void main() {
  late SessionService session;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    session = SessionService(
      AppConfig(baseUrl: 'https://example.invalid'),
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(session.dispose);
  });

  test('Nạp lại đúng tùy chọn sau khi đổi tài khoản và quay lại', () async {
    final saved = <(int, UserSetting), String>{};
    final settings = SettingsController.withPreferences(
      session: session,
      read: (id, key) async => saved[(id, key)],
      write: (id, key, value) async {
        saved[(id, key)] = value;
      },
    );
    addTearDown(settings.dispose);
    await session.start(_account(1));
    await settings.ready;
    await settings.setThemeMode(ThemeMode.system);
    await settings.setFrontCamera(false);
    await settings.setInputId('wired-headset');
    await settings.setOutputId('bluetooth');
    await settings.setShowNotificationBadge(false);
    await settings.switchAccount();
    await session.start(_account(2));
    await settings.ready;
    expect(settings.themeMode, ThemeMode.light);
    expect(settings.frontCamera, isTrue);
    expect(settings.speakerphone, isTrue);
    expect(settings.inputId, 'builtin');
    expect(settings.outputId, 'speaker');
    expect(settings.showNotificationBadge, isTrue);
    await settings.switchAccount();
    await session.start(_account(1));
    await settings.ready;
    expect(settings.themeModeLabel, 'Theo hệ thống');
    expect(settings.frontCamera, isFalse);
    expect(settings.speakerphone, isFalse);
    expect(settings.inputId, 'wired-headset');
    expect(settings.outputId, 'bluetooth');
    expect(settings.showNotificationBadge, isFalse);
  });

  test(
    'Gộp lựa chọn mic cũ vào Mic trên máy và giữ lựa chọn tai nghe',
    () async {
      const old = [
        'auto',
        'microphone-back',
        'microphone-',
        'bluetooth',
        'wired-headset',
      ];
      final settings = SettingsController.withPreferences(
        session: session,
        read: (id, key) async =>
            key == UserSetting.microphone ? old[id - 1] : null,
        write: (_, key, value) async {},
      );
      addTearDown(settings.dispose);
      for (final (index, value) in old.indexed) {
        await session.start(_account(index + 1));
        await settings.ready;
        expect(settings.inputId, index < 3 ? 'builtin' : value);
        await settings.switchAccount();
      }
    },
  );

  test('Đọc cài đặt loa của phiên bản chỉ có công tắc', () async {
    final settings = SettingsController.withPreferences(
      session: session,
      read: (id, key) async =>
          key == UserSetting.speakerphone ? (id == 1).toString() : null,
      write: (_, key, value) async {},
    );
    addTearDown(settings.dispose);
    await session.start(_account(1));
    await settings.ready;
    expect(settings.outputId, 'speaker');
    await settings.switchAccount();
    await session.start(_account(2));
    await settings.ready;
    expect(settings.outputId, 'auto');
  });

  test('Đọc chậm không thay lựa chọn mới, ghi nhanh vẫn đúng thứ tự', () async {
    final camera = Completer<String?>();
    final firstWrite = Completer<void>();
    final writes = <String>[];
    final settings = SettingsController.withPreferences(
      session: session,
      read: (_, key) async => key == UserSetting.camera ? camera.future : null,
      write: (_, key, value) async {
        if (writes.isEmpty) await firstWrite.future;
        writes.add(value);
      },
    );
    addTearDown(settings.dispose);
    await session.start(_account(1));
    final one = settings.setFrontCamera(true);
    final two = settings.setFrontCamera(false);
    camera.complete('front');
    await settings.ready;
    expect(settings.frontCamera, isFalse);
    firstWrite.complete();
    await Future.wait([one, two]);
    expect(writes, ['front', 'back']);
  });

  test(
    'Lỗi ghi giữ lựa chọn trong phiên và hết khi lưu lại thành công',
    () async {
      var fail = true;
      final settings = SettingsController.withPreferences(
        session: session,
        read: (_, key) async => null,
        write: (_, key, value) async {
          if (fail) throw StateError('offline');
        },
      );
      addTearDown(settings.dispose);
      await session.start(_account(1));
      await settings.setSpeakerphone(false);
      expect(settings.speakerphone, isFalse);
      expect(settings.preferenceError?.code, 'STORAGE_ERROR');
      fail = false;
      await settings.setSpeakerphone(true);
      expect(settings.preferenceError, isNull);
    },
  );

  testWidgets('Chọn camera và loa ưu tiên không tự bật camera hoặc micro', (
    tester,
  ) async {
    final effects = EffectController.offline();
    final media = MediaController(
      effects,
      initialFrontCamera: false,
      initialInputId: 'builtin',
      initialOutputId: 'earpiece',
    );
    try {
      await media.loadInitialDevices();
      expect(media.camera.selectedDevice?.isFrontFacing, isFalse);
      expect(media.speakerphoneOn, isFalse);
      expect(media.audio.selectedDeviceId, 'microphone-');
      await media.selectCameraDevice('front');
      await media.loadInitialDevices();
      expect(media.camera.selectedDevice?.isFrontFacing, isTrue);
      expect(media.cameraEnabled, isFalse);
      expect(media.micEnabled, isFalse);
    } finally {
      media.dispose();
      effects.dispose();
    }
  });
}
