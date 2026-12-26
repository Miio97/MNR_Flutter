import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/api/notification_api.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/controller/home_controller.dart';
import 'package:mnr_flutter/controller/schedule_controller.dart';
import 'package:mnr_flutter/controller/settings_controller.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/session_service.dart';

void main() {
  group('AvatarCacheService', () {
    test('Lưu, đọc và xóa cache ảnh đại diện theo userId', () async {
      final tempDir = await Directory.systemTemp.createTemp('mmr_avatar_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final cache = AvatarCacheService(AppConfig(), baseDirectory: tempDir);
      expect(await cache.read(9), isNull);

      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      await cache.save(9, 'v1', bytes);

      final loaded = await cache.read(9);
      expect(loaded, isNotNull);
      expect(loaded!.version, 'v1');
      expect(loaded.bytes, bytes);

      await cache.clear(9);
      expect(await cache.read(9), isNull);
    });
  });

  group('HomeController catalog sync', () {
    test('Phân tách phòng đang hoạt động, phòng gần đây và áp dụng delta', () {
      final session = SessionService(AppConfig());
      final controller = HomeController(session: session);
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });

      controller.applyCatalog(
        RoomCatalog.fromJson({
          'watchId': 'lobby_1',
          'snapshot': true,
          'revision': 1,
          'rooms': [
            {
              'id': 71,
              'name': 'Phòng thiết kế',
              'code': 'MMR-ACTIVE1',
              'hostId': 9,
              'createdAt': '2026-05-05T08:00:00Z',
              'status': 'DANG_HOAT_DONG',
              'locked': false,
              'capacity': 0,
              'people': 4,
              'participants': const [],
            },
            {
              'id': 72,
              'name': 'Trao đổi nhanh',
              'code': 'MMR-CLOSED1',
              'hostId': 9,
              'createdAt': '2026-05-04T08:00:00Z',
              'recentAt': '2026-05-05T07:00:00Z',
              'status': 'DA_DONG',
              'locked': false,
              'capacity': 20,
              'people': 3,
              'participants': const [],
            },
          ],
          'removed': const [],
          'evicted': const [],
          'cleaning': [72],
        }),
      );

      expect(controller.activeRooms.map((r) => r.id), [71]);
      expect(controller.recentRooms.map((r) => r.id), [72]);
      expect(controller.isCleaning(72), isTrue);

      // Delta cùng watchId, revision nối tiếp -> xóa 71, cập nhật cleaning rỗng
      controller.applyCatalog(
        RoomCatalog.fromJson({
          'watchId': 'lobby_1',
          'snapshot': false,
          'revision': 2,
          'rooms': const [],
          'removed': [71],
          'evicted': const [],
          'cleaning': const [],
        }),
      );

      expect(controller.activeRooms, isEmpty);
      expect(controller.recentRooms.map((r) => r.id), [72]);
      expect(controller.isCleaning(72), isFalse);

      // Bỏ qua delta sai watchId
      controller.applyCatalog(
        RoomCatalog.fromJson({
          'watchId': 'other_watch',
          'snapshot': false,
          'revision': 3,
          'rooms': const [],
          'removed': [72],
          'evicted': const [],
          'cleaning': const [],
        }),
      );
      expect(controller.recentRooms.map((r) => r.id), [72]);
    });
  });

  group('ScheduleController Vietnam time', () {
    test('Quy đổi đúng mốc giao ngày Việt Nam UTC+7', () {
      final utc = DateTime.parse('2026-05-05T17:15:00Z');
      expect(ScheduleController.formatVietnamDate(utc), '2026-05-06');
      expect(ScheduleController.formatVietnamClock(utc), '00:15');
      expect(ScheduleController.formatVietnamDayMonth(utc), '06/05');
    });
  });

  group('AccountController & NotificationApi & SettingsController', () {
    test('Tạo chữ cái đầu từ tên hiển thị', () {
      expect(AccountController.initialsOf('Nguyễn Minh Anh'), 'MA');
      expect(AccountController.initialsOf('Ngọc'), 'N');
      expect(AccountController.initialsOf('   '), 'K');
    });

    test('Giải mã INBOX_PAGE đúng trường unread và avatarVersion', () {
      final page = InboxPage.fromJson({
        'items': [
          {
            'id': 120,
            'kind': 'INVITE',
            'detail': 'Mời vào phòng',
            'created': 1746432000000,
            'read': false,
            'joinCode': 'MMR-TEST',
            'invitationId': 'i_test',
          },
        ],
        'unread': 2,
        'avatarVersion': 'v_abc',
        'more': true,
      });

      expect(page.unread, 2);
      expect(page.avatarVersion, 'v_abc');
      expect(page.more, isTrue);
      expect(page.items.single.joinCode, 'MMR-TEST');
      expect(page.items.single.invitationId, 'i_test');
    });

    test('SettingsController đổi ThemeMode và ngôn ngữ', () async {
      final session = SessionService(AppConfig());
      final settings = SettingsController(session: session);
      addTearDown(() {
        settings.dispose();
        session.dispose();
      });

      expect(settings.themeMode, ThemeMode.light);
      await settings.setThemeMode(ThemeMode.dark);
      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.themeModeLabel, 'Tối');

      await settings.setLanguage('en');
      expect(settings.languageLabel, 'English');
    });
  });
}
