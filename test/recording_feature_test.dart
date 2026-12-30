import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/account_controller.dart';
import 'package:mnr_flutter/controller/home_controller.dart';
import 'package:mnr_flutter/controller/notification_controller.dart';
import 'package:mnr_flutter/controller/recording_controller.dart';
import 'package:mnr_flutter/controller/schedule_controller.dart';
import 'package:mnr_flutter/controller/settings_controller.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/recording.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/avatar_cache_service.dart';
import 'package:mnr_flutter/services/recording_service.dart';
import 'package:mnr_flutter/services/room_session_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/screens/home_screen.dart';
import 'package:mnr_flutter/ui/screens/recording_player_screen.dart';
import 'package:mnr_flutter/ui/screens/recording_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';
import 'package:path/path.dart' as p;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Platform giả lập cho `video_player` nhưng đọc và kiểm tra trực tiếp tệp MP4 thật trên đĩa.
final class _RealFileCheckingVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _events = {};
  final Map<int, Duration> _positions = {};
  final Map<int, double> _volumes = {};
  final Map<int, bool> _playing = {};
  final Set<int> disposedPlayerIds = <int>{};
  int _nextId = 1;

  int get activePlayersCount => _events.length;
  bool isPlaying(int id) => _playing[id] ?? false;
  Duration positionOf(int id) => _positions[id] ?? Duration.zero;
  double volumeOf(int id) => _volumes[id] ?? 1.0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final uriStr = options.dataSource.uri ?? '';
    final filePath = uriStr.startsWith('file://')
        ? Uri.parse(uriStr).toFilePath()
        : uriStr;
    final file = File(filePath);
    if (!file.existsSync()) {
      throw StateError('Video file missing: $filePath');
    }
    final bytes = file.readAsBytesSync();
    if (bytes.length < 16) {
      throw const FormatException('Truncated MP4 file');
    }
    final signature = ascii.decode(bytes.sublist(4, 8), allowInvalid: true);
    if (signature != 'ftyp' && signature != 'moov' && signature != 'free') {
      throw FormatException('Invalid MP4 signature: $signature');
    }

    final id = _nextId++;
    late final StreamController<VideoEvent> controller;
    controller = StreamController<VideoEvent>.broadcast(
      onListen: () {
        scheduleMicrotask(() {
          if (!controller.isClosed) {
            controller.add(
              VideoEvent(
                eventType: VideoEventType.initialized,
                duration: const Duration(seconds: 30),
                size: const Size(640, 360),
              ),
            );
          }
        });
      },
    );
    _events[id] = controller;
    _positions[id] = Duration.zero;
    _volumes[id] = 1.0;
    _playing[id] = false;
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      _events[playerId]?.stream ?? const Stream<VideoEvent>.empty();

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {
    _playing[playerId] = true;
    _events[playerId]?.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: true,
      ),
    );
  }

  @override
  Future<void> pause(int playerId) async {
    _playing[playerId] = false;
    _events[playerId]?.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: false,
      ),
    );
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    _volumes[playerId] = volume;
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    _positions[playerId] = position;
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async =>
      _positions[playerId] ?? Duration.zero;

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      ColoredBox(key: ValueKey<int>(options.playerId), color: Colors.black);

  @override
  Future<void> dispose(int playerId) async {
    disposedPlayerIds.add(playerId);
    _playing.remove(playerId);
    _positions.remove(playerId);
    _volumes.remove(playerId);
    final stream = _events.remove(playerId);
    await stream?.close();
  }
}

final class _FakeMediaProbe implements RecordingMediaProbe {
  const _FakeMediaProbe({this.createThumbnail = false});

  final bool createThumbnail;

  @override
  Future<RecordingProbeData> probe({
    required String videoPath,
    String? thumbnailOutputPath,
  }) async {
    final file = File(videoPath);
    if (!file.existsSync()) {
      throw const RecordingException(
        RecordingErrorCode.fileMissing,
        'File đã bị di chuyển hoặc không còn tồn tại.',
      );
    }
    final bytes = file.readAsBytesSync();
    if (bytes.length < 16 ||
        ascii.decode(bytes.sublist(4, 8), allowInvalid: true) != 'ftyp') {
      return const RecordingProbeData(isCorrupted: true);
    }
    String? thumb;
    if (createThumbnail && thumbnailOutputPath != null) {
      // Tạo ảnh PNG 1x1 hợp lệ làm thumbnail kiểm thử.
      final png1x1 = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      );
      final out = File(thumbnailOutputPath);
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(png1x1, flush: true);
      thumb = out.path;
    }
    return RecordingProbeData(
      duration: const Duration(seconds: 3),
      width: 640,
      height: 360,
      thumbnailPath: thumb,
    );
  }
}

final class _FakeFilePicker implements RecordingFilePicker {
  PickedVideoFile? nextResult;
  int callCount = 0;

  @override
  Future<PickedVideoFile?> pickMp4Video() async {
    callCount++;
    return nextResult;
  }
}

final class _FakeShareHandler implements RecordingShareHandler {
  RecordingShareOutcome nextOutcome = RecordingShareOutcome.shared;
  final List<RecordingModel> sharedItems = <RecordingModel>[];

  @override
  Future<RecordingShareOutcome> shareVideo({
    required RecordingModel recording,
    Rect? sharePositionOrigin,
  }) async {
    sharedItems.add(recording);
    return nextOutcome;
  }
}

SessionService _createMockSession(AppConfig config) {
  return SessionService(
    config,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/config') {
        return http.Response('{}', 200);
      }
      if (request.url.path == '/api/v1/rooms') {
        return http.Response(
          '{"success":true,"code":"OK","rooms":[],"hasMoreRooms":false}',
          200,
        );
      }
      if (request.url.path == '/api/v1/avatar/get') {
        return http.Response('{"success":true,"version":""}', 200);
      }
      return http.Response('{"success":true,"code":"OK"}', 200);
    }),
  );
}

Future<void> _signInUser(
  SessionService session, {
  required int id,
  required String username,
  required String displayName,
}) async {
  await session.start(
    AuthResponse.fromJson({
      'success': true,
      'code': 'OK',
      'user': {'id': id, 'username': username, 'displayName': displayName},
      'token': 't' * 43,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(hours: 2))
          .toIso8601String(),
    }),
    remember: false,
  );
}

void main() {
  final sampleMp4File = File('test/fixtures/sample_recording.mp4');
  late VideoPlayerPlatform originalVideoPlatform;
  late _RealFileCheckingVideoPlayerPlatform fakeVideoPlatform;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    expect(
      sampleMp4File.existsSync(),
      isTrue,
      reason:
          'Fixture MP4 thật phải tồn tại ở test/fixtures/sample_recording.mp4',
    );
    originalVideoPlatform = VideoPlayerPlatform.instance;
    fakeVideoPlatform = _RealFileCheckingVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakeVideoPlatform;
  });

  tearDown(() {
    VideoPlayerPlatform.instance = originalVideoPlatform;
  });

  group('RecordingFileName & RecordingSearch', () {
    test(
      'Đặt tên file theo chuẩn Desktop, lọc ký tự cấm và phân tích ngược',
      () {
        final time = DateTime(2026, 12, 25, 14, 30, 5, 125);
        final name = RecordingFileName.build(
          meetingName: 'Họp: Đồ án / Nhóm <A>?*',
          recordedAt: time,
        );
        expect(name, 'Họp_ Đồ án _ Nhóm _A_20261225_143005_125.mp4');

        final parsed = RecordingFileName.parse(name);
        expect(parsed.meetingName, 'Họp_ Đồ án _ Nhóm _A');
        expect(parsed.recordedAt, time.toUtc());
      },
    );

    test(
      'Tìm kiếm tiếng Việt có dấu, không dấu, chữ hoa/thường và ngày ghi',
      () {
        final item = RecordingModel(
          id: 'rec_1',
          meetingName: 'Đánh giá Đồ án Cuối kỳ',
          fileName: 'Danh_gia_Do_an_20261224_093000_000.mp4',
          filePath: '/tmp/Danh_gia_Do_an_20261224_093000_000.mp4',
          recordedAt: DateTime(2026, 12, 24, 9, 30).toUtc(),
          duration: const Duration(minutes: 12, seconds: 5),
          fileSize: 1048576,
          ownerId: 7,
        );

        expect(RecordingSearch.matches(item, 'Đánh giá đồ án'), isTrue);
        expect(RecordingSearch.matches(item, 'danh gia do an'), isTrue);
        expect(RecordingSearch.matches(item, 'DANH GIA CUOI KY'), isTrue);
        expect(RecordingSearch.matches(item, '24/12/2026'), isTrue);
        expect(RecordingSearch.matches(item, '20261224'), isTrue);
        expect(RecordingSearch.matches(item, 'Danh_gia_Do_an'), isTrue);
        expect(RecordingSearch.matches(item, 'khong ton tai'), isFalse);
      },
    );
  });

  group('Ghi hình trực tiếp vào thư viện', () {
    final config = AppConfig();
    late Directory directory;
    late RecordingService service;
    late RecordingController recordings;
    late SessionService session;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('mmr_live_capture_');
      service = RecordingService(
        config,
        baseDirectoryProvider: () async => directory,
        mediaProbe: const _FakeMediaProbe(createThumbnail: true),
      );
      session = _createMockSession(config);
      await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
      recordings = RecordingController(session: session, service: service);
      await recordings.refresh();
    });

    tearDown(() async {
      recordings.dispose();
      session.dispose();
      service.dispose();
      await directory.delete(recursive: true);
    });

    Future<RecordingDraft> prepare() => recordings.prepareCapture(
      meetingName: 'Họp nhóm',
      meetingId: 'r_live',
      recordedAt: DateTime(2026, 12, 25, 12, 34, 56),
    );

    test(
      'Ẩn tệp đang ghi, dừng hai lần chỉ tạo một mục và tự tải lại',
      () async {
        final draft = await prepare();
        expect(await File(draft.path).length(), 0);
        await sampleMp4File.copy(draft.path);
        final secondService = RecordingService(
          config,
          baseDirectoryProvider: () async => directory,
          mediaProbe: const _FakeMediaProbe(),
        );
        addTearDown(secondService.dispose);
        expect(await secondService.loadRecordings(7), isEmpty);
        final updated = Completer<void>();
        recordings.addListener(() {
          if (recordings.managedCount == 1 && !updated.isCompleted) {
            updated.complete();
          }
        });
        final results = await Future.wait([draft.complete(), draft.complete()]);
        await updated.future.timeout(const Duration(seconds: 5));
        await draft.discard();
        final saved = recordings.allRecordings.single;
        expect(results.map((e) => e.id), everyElement(saved.id));
        expect(saved.meetingId, 'r_live');
        expect(saved.meetingName, 'Họp nhóm');
        expect(saved.fileName, 'Họp nhóm_20261225_123456_000.mp4');
        expect(saved.duration, const Duration(seconds: 3));
        expect(saved.resolutionLabel, '640×360');
        expect(File(saved.thumbnailPath!).existsSync(), isTrue);
        expect(File(draft.path).existsSync(), isFalse);
        expect(File(saved.filePath).lengthSync(), sampleMp4File.lengthSync());
        final reloaded = await secondService.loadRecordings(7);
        expect(reloaded.single.id, saved.id);
        expect(reloaded.single.meetingId, 'r_live');
      },
    );

    test('Hủy hoặc tệp dở không để lại video trong thư viện', () async {
      final cancelled = await prepare();
      await cancelled.discard();
      await cancelled.discard();
      await expectLater(
        cancelled.complete(),
        throwsA(isA<RecordingException>()),
      );
      final invalid = await prepare();
      await File(invalid.path).writeAsString('mp4 chưa hoàn tất');
      await expectLater(
        invalid.complete(),
        throwsA(
          isA<RecordingException>().having(
            (e) => e.code,
            'code',
            RecordingErrorCode.corruptedVideo,
          ),
        ),
      );
      expect(File(invalid.path).parent.listSync(), isEmpty);
      expect(await service.loadRecordings(7), isEmpty);
    });

    test('Đổi tài khoản lúc dừng vẫn lưu cho đúng người bắt đầu', () async {
      final draft = await prepare();
      await sampleMp4File.copy(draft.path);
      await session.logout();
      await expectLater(prepare(), throwsA(isA<RecordingException>()));
      await _signInUser(session, id: 8, username: 'u8', displayName: 'Nam');
      final saved = await draft.complete();
      await recordings.refresh();
      expect(saved.ownerId, 7);
      expect(recordings.activeUserId, 8);
      expect(recordings.allRecordings, isEmpty);
      expect((await service.loadRecordings(7)).single.id, saved.id);
    });

    test('Tên dài không tạo tệp bị ẩn hoặc vượt giới hạn Android', () {
      final name = RecordingFileName.build(
        meetingName: '~${'ộ' * 79}😀',
        recordedAt: DateTime(2026, 12, 25),
        collisionIndex: 999,
      );
      expect(name, startsWith('ộ'));
      expect(utf8.encode(name).length, lessThanOrEqualTo(255));
    });
  });

  group('RecordingService & RecordingController (Dữ liệu cục bộ, Bảo mật, Vòng đời)', () {
    test('Đăng ký bản ghi hoàn tất không trùng lặp, bỏ qua file đang ghi dở và giữ dữ liệu sau khởi động lại', () async {
      final tempDir = await Directory.systemTemp.createTemp('mmr_rec_persist_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final config = AppConfig();
      final service1 = RecordingService(
        config,
        baseDirectoryProvider: () async => tempDir,
        mediaProbe: const _FakeMediaProbe(createThumbnail: true),
      );
      addTearDown(service1.dispose);

      final fixedTime = DateTime(2026, 12, 25, 10, 15, 30, 500);
      // 1. Đăng ký lần đầu từ MP4 thật -> sao chép vào thư mục tài khoản 7
      final first = await service1.registerCompletedRecording(
        userId: 7,
        sourceFilePath: sampleMp4File.path,
        meetingName: 'Họp triển khai Mobile',
        meetingId: 'r_mobile_1',
        recordedAt: fixedTime,
      );
      expect(await File(first.filePath).exists(), isTrue);
      expect(first.thumbnailPath, isNotNull);
      expect(await File(first.thumbnailPath!).exists(), isTrue);
      expect(first.fileName, contains('20261225_101530_500.mp4'));

      // 2. Đăng ký lại chính file đã nằm trong thư mục videos -> không tạo bản ghi trùng
      final duplicateReg = await service1.registerCompletedRecording(
        userId: 7,
        sourceFilePath: first.filePath,
        meetingName: 'Họp triển khai Mobile',
        meetingId: 'r_mobile_1',
        recordedAt: fixedTime,
      );
      expect(duplicateReg.id, first.id);
      expect(await service1.loadRecordings(7), hasLength(1));

      // 3. Đăng ký bản ghi thứ hai cùng tên cùng mili-giây từ nguồn ngoài -> tự tránh ghi đè (_1.mp4)
      final second = await service1.registerCompletedRecording(
        userId: 7,
        sourceFilePath: sampleMp4File.path,
        meetingName: 'Họp triển khai Mobile',
        recordedAt: fixedTime,
      );
      expect(second.filePath, isNot(first.filePath));
      expect(second.fileName, endsWith('_1.mp4'));

      // 4. Đặt một file đang ghi dở (.part, .tmp và file đánh dấu in-progress) vào videos/ -> không được nạp
      final videosDir = File(first.filePath).parent;
      await File(p.join(videosDir.path, 'DangGhi.mp4.part'))
          .writeAsBytes(await sampleMp4File.readAsBytes());
      final activeFile = File(
        p.join(videosDir.path, 'DangGhiTrucTiep_20261225_110000_000.mp4'),
      );
      service1.markRecordingInProgress(activeFile.path);
      await activeFile.writeAsBytes(await sampleMp4File.readAsBytes());

      final loadedBeforeFinish = await service1.loadRecordings(7);
      expect(loadedBeforeFinish, hasLength(2));

      // 5. Mô phỏng khởi động lại ứng dụng (tạo service & controller mới trên cùng thư mục)
      service1.unmarkRecordingInProgress(activeFile.path);
      await activeFile.delete();

      final picker = _FakeFilePicker()
        ..nextResult = PickedVideoFile(
          path: sampleMp4File.path,
          name: 'External_Clip.mp4',
        );
      final serviceAfterRestart = RecordingService(
        config,
        baseDirectoryProvider: () async => tempDir,
        mediaProbe: const _FakeMediaProbe(createThumbnail: true),
        filePicker: picker,
      );
      final session1 = _createMockSession(config);
      await _signInUser(session1, id: 7, username: 'user7', displayName: 'Mai');
      final controller1 = RecordingController(
        session: session1,
        service: serviceAfterRestart,
      );
      await controller1.refresh();
      expect(controller1.managedCount, 2);

      // Mở thêm 1 video bên ngoài trong phiên 1
      final ext = await controller1.pickExternalVideo();
      expect(ext, isNotNull);
      expect(ext!.isExternal, isTrue);
      expect(controller1.totalCount, 3);

      controller1.dispose();
      session1.dispose();

      // Khởi động lại lần 2 -> giữ nguyên 2 bản ghi đã lưu, video bên ngoài không còn
      final serviceRestart2 = RecordingService(
        config,
        baseDirectoryProvider: () async => tempDir,
        mediaProbe: const _FakeMediaProbe(createThumbnail: true),
      );
      final session2 = _createMockSession(config);
      await _signInUser(session2, id: 7, username: 'user7', displayName: 'Mai');
      final controller2 = RecordingController(
        session: session2,
        service: serviceRestart2,
      );
      addTearDown(() {
        controller2.dispose();
        session2.dispose();
      });
      await controller2.refresh();
      expect(controller2.totalCount, 2);
      expect(controller2.externalCount, 0);
    });

    test('Cô lập dữ liệu giữa các tài khoản và an toàn khi đổi tài khoản lúc đang tải', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'mmr_rec_accounts_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final config = AppConfig();
      final slowGate = Completer<void>();
      var interceptUser7 = false;

      final service = RecordingService(
        config,
        baseDirectoryProvider: () async => tempDir,
        mediaProbe: _FakeMediaProbeWithHook(() async {
          if (interceptUser7 && !slowGate.isCompleted) {
            await slowGate.future;
          }
        }),
      );

      await service.registerCompletedRecording(
        userId: 7,
        sourceFilePath: sampleMp4File.path,
        meetingName: 'Bí mật Tài khoản 7',
      );
      await service.registerCompletedRecording(
        userId: 8,
        sourceFilePath: sampleMp4File.path,
        meetingName: 'Cuộc họp Tài khoản 8',
      );

      final session = _createMockSession(config);
      final controller = RecordingController(
        session: session,
        service: service,
      );
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });

      // Đăng nhập tài khoản 7, đặt file mới chưa index để buộc probe chậm khi refresh
      await _signInUser(session, id: 7, username: 'u7', displayName: 'User 7');
      await controller.refresh();
      expect(controller.allRecordings.map((e) => e.meetingName), [
        'Bí mật Tài khoản 7',
      ]);

      final extraU7File = await service.allocateRecordingOutputFile(
        userId: 7,
        meetingName: 'Tải chậm TK7',
      );
      await sampleMp4File.copy(extraU7File.path);
      interceptUser7 = true;

      // Bắt đầu refresh chậm cho TK7 rồi lập tức đăng xuất và đăng nhập sang TK8
      final inFlightRefresh = controller.refresh();
      await session.logout();
      expect(controller.allRecordings, isEmpty);

      interceptUser7 = false;
      await _signInUser(session, id: 8, username: 'u8', displayName: 'User 8');
      slowGate.complete();
      await inFlightRefresh;
      await controller.refresh();

      // Tuyệt đối không lộ bản ghi của TK7 sang TK8
      expect(controller.allRecordings.map((e) => e.meetingName), [
        'Cuộc họp Tài khoản 8',
      ]);
      expect(controller.allRecordings.every((e) => e.ownerId == 8), isTrue);
    });

    test('Xóa an toàn qua thùng rác: chặn xóa file ngoài, không xóa vĩnh viễn khi thùng rác lỗi', () async {
      final tempDir = await Directory.systemTemp.createTemp('mmr_rec_trash_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final externalCopy = File(
        p.join(tempDir.path, 'User_Original_Video.mp4'),
      );
      await sampleMp4File.copy(externalCopy.path);

      var failTrashMove = true;
      final picker = _FakeFilePicker()
        ..nextResult = PickedVideoFile(
          path: externalCopy.path,
          name: 'User_Original_Video.mp4',
        );

      final config = AppConfig();
      final service = RecordingService(
        config,
        baseDirectoryProvider: () async => tempDir,
        mediaProbe: const _FakeMediaProbe(createThumbnail: true),
        filePicker: picker,
        trashFileMover: (src, dst) async {
          if (failTrashMove) {
            throw const FileSystemException('Simulated trash failure');
          }
          await dst.parent.create(recursive: true);
          await src.rename(dst.path);
        },
      );
      final session = _createMockSession(config);
      await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
      final controller = RecordingController(
        session: session,
        service: service,
      );
      addTearDown(() {
        controller.dispose();
        session.dispose();
      });

      final managed = await controller.registerCompletedRecording(
        sourceFilePath: sampleMp4File.path,
        meetingName: 'Bản ghi cần bảo vệ',
      );
      final externalItem = (await controller.pickExternalVideo())!;

      // 1. Không cho phép xóa video gốc bên ngoài
      await expectLater(
        () => controller.deleteRecording(externalItem),
        throwsA(
          isA<RecordingException>().having(
            (e) => e.code,
            'code',
            RecordingErrorCode.externalDeleteForbidden,
          ),
        ),
      );
      expect(await externalCopy.exists(), isTrue);

      // 2. Khi chuyển vào thùng rác thất bại -> KHÔNG xóa vĩnh viễn, giữ nguyên file và danh sách
      await expectLater(
        () => controller.deleteRecording(managed),
        throwsA(
          isA<RecordingException>().having(
            (e) => e.code,
            'code',
            RecordingErrorCode.trashFailed,
          ),
        ),
      );
      expect(await File(managed.filePath).exists(), isTrue);
      expect(controller.managedCount, 1);

      // 3. Khi thùng rác hoạt động bình thường -> chuyển sang trash/ và có thể khôi phục
      failTrashMove = false;
      await controller.deleteRecording(managed);
      expect(await File(managed.filePath).exists(), isFalse);
      expect(controller.managedCount, 0);

      final restored = await controller.restoreDeletedRecording(managed.id);
      expect(restored, isNotNull);
      expect(await File(restored!.filePath).exists(), isTrue);
      expect(controller.managedCount, 1);
    });
  });

  group('RecordingScreen & RecordingPlayerScreen Widget Tests', () {
    testWidgets(
      'Trạng thái trống, danh sách nhiều bản ghi theo thứ tự/nhóm, tìm kiếm không dấu, không kết quả và xóa từ khóa',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync('mmr_ui_search_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final now = DateTime(2026, 12, 25, 15, 0);
        final config = AppConfig();
        final service = RecordingService(
          config,
          baseDirectoryProvider: () async => tempDir,
          mediaProbe: const _FakeMediaProbe(),
        );
        final session = _createMockSession(config);
        await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
        final controller = RecordingController(
          session: session,
          service: service,
          clock: () => now,
        );
        addTearDown(() {
          controller.dispose();
          session.dispose();
        });

        await tester.pumpWidget(
          SessionScope(
            session: session,
            child: MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: Scaffold(body: RecordingScreen(controller: controller)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Kịch bản 1: Trạng thái trống
        expect(find.text('BẢN GHI'), findsOneWidget);
        expect(find.text('Danh sách bản ghi'), findsOneWidget);
        expect(find.text('Chưa có bản ghi nào'), findsOneWidget);
        expect(find.text('0 bản ghi'), findsOneWidget);

        // Kịch bản 2: Thêm 3 bản ghi ở Trước đó, Hôm qua, Hôm nay -> kiểm tra thứ tự mới nhất ở đầu
        await controller.registerCompletedRecording(
          sourceFilePath: sampleMp4File.path,
          meetingName: 'Họp Khởi động Dự án',
          recordedAt: DateTime(2026, 12, 20, 8, 30),
        );
        await controller.registerCompletedRecording(
          sourceFilePath: sampleMp4File.path,
          meetingName: 'Đánh giá Thiết kế Giao diện',
          recordedAt: DateTime(2026, 12, 24, 14, 0),
        );
        await controller.registerCompletedRecording(
          sourceFilePath: sampleMp4File.path,
          meetingName: 'Tổng kết Sprint Cuối năm',
          recordedAt: DateTime(2026, 12, 25, 11, 15),
        );
        await tester.pumpAndSettle();

        expect(find.text('3 bản ghi'), findsOneWidget);
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.text('Hôm qua'), findsOneWidget);
        expect(find.text('Trước đó'), findsOneWidget);

        final yNewest = tester
            .getTopLeft(find.text('Tổng kết Sprint Cuối năm'))
            .dy;
        final yMiddle = tester
            .getTopLeft(find.text('Đánh giá Thiết kế Giao diện'))
            .dy;
        expect(yNewest, lessThan(yMiddle));

        // Kịch bản 3: Tìm kiếm không dấu + chữ hoa/thường
        final searchField = find.byKey(const Key('recording-search-field'));
        await tester.enterText(searchField, 'DANH GIA THIET KE');
        await tester.pumpAndSettle();

        expect(find.text('Tìm thấy 1/3 bản ghi'), findsOneWidget);
        expect(find.text('Đánh giá Thiết kế Giao diện'), findsOneWidget);
        expect(find.text('Tổng kết Sprint Cuối năm'), findsNothing);

        // Kịch bản 4: Tìm kiếm không có kết quả (khác biệt rõ với trạng thái trống)
        await tester.enterText(searchField, 'tu khoa khong khop');
        await tester.pumpAndSettle();

        expect(find.text('Không tìm thấy kết quả phù hợp'), findsOneWidget);
        expect(find.text('Chưa có bản ghi nào'), findsNothing);

        // Kịch bản 5: Xóa từ khóa khôi phục toàn bộ danh sách
        await tester.tap(find.byKey(const Key('recording-search-clear')));
        await tester.pumpAndSettle();

        expect(find.text('3 bản ghi'), findsOneWidget);
        expect(find.text('Tổng kết Sprint Cuối năm'), findsOneWidget);
        expect(find.text('Đánh giá Thiết kế Giao diện'), findsOneWidget);
      },
    );

    testWidgets(
      'Chọn video / hủy chọn, phát MP4 thật, tạm dừng, tua, tắt tiếng, chuyển nền, đóng trình phát, chia sẻ và xóa',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync('mmr_ui_actions_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final externalMp4 = File(p.join(tempDir.path, 'Video_Ben_Ngoai.mp4'));
        sampleMp4File.copySync(externalMp4.path);

        final picker = _FakeFilePicker();
        final shareHandler = _FakeShareHandler();
        final config = AppConfig();
        final service = RecordingService(
          config,
          baseDirectoryProvider: () async => tempDir,
          mediaProbe: const _FakeMediaProbe(),
          filePicker: picker,
          shareHandler: shareHandler,
        );
        final session = _createMockSession(config);
        await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
        final controller = RecordingController(
          session: session,
          service: service,
        );
        addTearDown(() {
          controller.dispose();
          session.dispose();
        });

        await tester.pumpWidget(
          SessionScope(
            session: session,
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(body: RecordingScreen(controller: controller)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Kịch bản 6a: Hủy chọn video -> không lỗi, vẫn ở giao diện trống
        picker.nextResult = null;
        await tester.tap(find.byKey(const Key('recording-pick-video-button')));
        await tester.pumpAndSettle();
        expect(picker.callCount, 1);
        expect(find.text('Chưa có bản ghi nào'), findsOneWidget);

        // Kịch bản 6b + 7 + 8: Chọn video MP4 thật -> tự mở trình phát và phát ngay
        picker.nextResult = PickedVideoFile(
          path: externalMp4.path,
          name: 'Video_Ben_Ngoai.mp4',
        );
        await tester.tap(find.byKey(const Key('recording-pick-video-button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        expect(find.byType(RecordingPlayerScreen), findsOneWidget);
        expect(fakeVideoPlatform.activePlayersCount, 1);
        expect(fakeVideoPlatform.isPlaying(1), isTrue);

        // Tua tới 10s rồi tua lùi 10s
        await tester.tap(find.byKey(const Key('recording-player-forward')));
        await tester.pump();
        expect(fakeVideoPlatform.positionOf(1), const Duration(seconds: 10));
        await tester.tap(find.byTooltip('Mốc thời gian'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thêm mốc tại 00:10'));
        await tester.pump();
        expect(find.byTooltip('Xóa mốc'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('recording-player-rewind')));
        await tester.pump();
        expect(fakeVideoPlatform.positionOf(1), Duration.zero);

        await tester.tap(find.byTooltip('Mốc thời gian'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, '00:10'));
        await tester.pumpAndSettle();
        expect(fakeVideoPlatform.positionOf(1), const Duration(seconds: 10));

        // Bật/tắt toàn màn hình không lỗi
        await tester.tap(find.byKey(const Key('recording-player-fullscreen')));
        await tester.pump();
        expect(find.byTooltip('Thoát toàn màn hình'), findsOneWidget);
        await tester.tap(find.byKey(const Key('recording-player-fullscreen')));
        await tester.pump();
        expect(find.byTooltip('Thoát toàn màn hình'), findsNothing);

        // Tắt âm thanh phát lại
        await tester.tap(find.byKey(const Key('recording-player-mute')));
        await tester.pump();
        expect(fakeVideoPlatform.volumeOf(1), 0.0);

        // Ứng dụng chuyển xuống nền theo đúng chuỗi trạng thái Flutter -> tự tạm dừng video
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(fakeVideoPlatform.isPlaying(1), isFalse);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        // Phát lại rồi tạm dừng bằng nút Play/Pause
        await tester.tap(find.byKey(const Key('recording-player-play-pause')));
        await tester.pump();
        expect(fakeVideoPlatform.isPlaying(1), isTrue);
        await tester.tap(find.byKey(const Key('recording-player-play-pause')));
        await tester.pump();
        expect(fakeVideoPlatform.isPlaying(1), isFalse);

        // Đóng trình phát -> giải phóng tài nguyên VideoPlayerController
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(find.byType(RecordingPlayerScreen), findsNothing);
        expect(
          fakeVideoPlatform.disposedPlayerIds.contains(1),
          isTrue,
          reason:
              'active=${fakeVideoPlatform.activePlayersCount}, '
              'disposed=${fakeVideoPlatform.disposedPlayerIds}, '
              'offstage=${find.byType(RecordingPlayerScreen, skipOffstage: false).evaluate().length}',
        );
        expect(tester.takeException(), isNull);

        // Video bên ngoài hiển thị nhãn 'Từ thiết bị' và menu ba chấm không cho phép xóa
        expect(find.text('Từ thiết bị'), findsOneWidget);
        await tester.tap(
          find.byKey(
            ValueKey<String>(
              'recording-more-${controller.allRecordings.single.id}',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Không áp dụng cho video gốc mở từ bên ngoài'),
          findsOneWidget,
        );
        // Nhấn vào dòng Xóa bản ghi đang bị khóa không làm mất tệp gốc
        await tester.tap(find.text('Xóa bản ghi'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(externalMp4.existsSync(), isTrue);
        // Đóng bottom sheet
        Navigator.of(tester.element(find.byType(RecordingScreen))).pop();
        await tester.pumpAndSettle();

        // Xóa danh sách phiên bằng đăng nhập lại rồi thêm 1 bản ghi quản lý để kiểm tra Chia sẻ & Xóa
        await session.logout();
        await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
        final managed = await controller.registerCompletedRecording(
          sourceFilePath: sampleMp4File.path,
          meetingName: 'Họp Nghiệm thu Bản ghi',
          meetingId: 'MMR-TEST999',
        );
        await tester.pumpAndSettle();

        // Kịch bản 9: Mở giao diện chia sẻ hệ thống (hủy và unavailable không báo thành công giả, shared mới báo)
        shareHandler.nextOutcome = RecordingShareOutcome.dismissed;
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chia sẻ'));
        await tester.pumpAndSettle();
        expect(shareHandler.sharedItems, hasLength(1));
        expect(find.textContaining('Đã chia sẻ bản ghi'), findsNothing);

        shareHandler.nextOutcome = RecordingShareOutcome.unavailable;
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chia sẻ'));
        await tester.pumpAndSettle();
        expect(shareHandler.sharedItems, hasLength(2));
        expect(find.textContaining('Đã chia sẻ bản ghi'), findsNothing);

        shareHandler.nextOutcome = RecordingShareOutcome.shared;
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chia sẻ'));
        await tester.pumpAndSettle();
        expect(shareHandler.sharedItems, hasLength(3));
        expect(find.textContaining('Đã chia sẻ bản ghi'), findsOneWidget);

        // Xem thông tin chi tiết
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thông tin chi tiết'));
        await tester.pumpAndSettle();
        expect(find.text('MMR-TEST999'), findsOneWidget);
        expect(find.text('Thư viện riêng của ứng dụng'), findsOneWidget);
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();

        // Kịch bản 10: Hủy xóa không làm mất dữ liệu
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa bản ghi'));
        await tester.pumpAndSettle();
        expect(find.text('Xóa bản ghi?'), findsOneWidget);
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        expect(find.text('Họp Nghiệm thu Bản ghi'), findsOneWidget);
        expect(File(managed.filePath).existsSync(), isTrue);

        // Kịch bản 11: Xóa bản ghi cuối cùng -> cập nhật lưu trữ và chuyển ngay về giao diện trống
        await tester.tap(
          find.byKey(ValueKey<String>('recording-more-${managed.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa bản ghi'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
        await tester.pumpAndSettle();

        expect(find.text('Chưa có bản ghi nào'), findsOneWidget);
        expect(File(managed.filePath).existsSync(), isFalse);
      },
    );

    testWidgets(
      'Xử lý tệp bị mất, video bị hỏng, lỗi đọc dữ liệu và chuyển tab IndexedStack trong HomeScreen',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync('mmr_ui_states_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        var simulateStorageFailure = false;
        final config = AppConfig();
        final service = RecordingService(
          config,
          baseDirectoryProvider: () async {
            if (simulateStorageFailure) {
              throw const FileSystemException('Storage unavailable');
            }
            return tempDir;
          },
          mediaProbe: const _FakeMediaProbe(),
        );
        final session = _createMockSession(config);
        await _signInUser(session, id: 7, username: 'u7', displayName: 'Mai');
        final home = HomeController(session: session);
        final recording = RecordingController(
          session: session,
          service: service,
        );
        final schedule = ScheduleController(session: session);
        final notification = NotificationController(session: session);
        final account = AccountController(
          session: session,
          avatarCache: AvatarCacheService(config, baseDirectory: tempDir),
        );
        final settings = SettingsController(session: session);
        final roomSession = RoomSessionService(session: session);
        addTearDown(() {
          roomSession.dispose();
          settings.dispose();
          account.dispose();
          notification.dispose();
          schedule.dispose();
          recording.dispose();
          home.dispose();
          session.dispose();
        });

        await tester.pumpWidget(
          SessionScope(
            session: session,
            child: HomeScope(
              home: home,
              recording: recording,
              schedule: schedule,
              notification: notification,
              account: account,
              settings: settings,
              roomSession: roomSession,
              child: MaterialApp(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                home: const HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Kịch bản 17: Đang ở tab Trang chủ, có file mới xuất hiện trong thư mục videos/ -> chuyển sang tab Bản ghi tự làm mới
        final droppedFile = await service.allocateRecordingOutputFile(
          userId: 7,
          meetingName: 'Họp Đồng bộ Khi Chuyển Tab',
        );
        sampleMp4File.copySync(droppedFile.path);

        await tester.tap(find.byIcon(Icons.smart_display_outlined));
        await tester.pumpAndSettle();
        expect(find.text('Họp Đồng bộ Khi Chuyển Tab'), findsOneWidget);

        // Kịch bản 13a: Tệp bị xóa/di chuyển bên ngoài -> nhấn vào thẻ báo file không còn tồn tại
        droppedFile.deleteSync();
        await tester.tap(find.text('Họp Đồng bộ Khi Chuyển Tab'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('File đã bị di chuyển hoặc không còn tồn tại'),
          findsWidgets,
        );

        // Kịch bản 13b: Tệp MP4 bị lỗi định dạng -> hiển thị thông báo video bị lỗi
        final corruptedSource = File(p.join(tempDir.path, 'broken.mp4'));
        corruptedSource.writeAsStringSync(
          'THIS_IS_NOT_A_VALID_MP4_STREAM_12345',
        );
        await recording.registerCompletedRecording(
          sourceFilePath: corruptedSource.path,
          meetingName: 'Bản ghi Hỏng Codec',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Video bị lỗi hoặc không được hỗ trợ'),
          findsOneWidget,
        );

        // Mở trình phát trực tiếp với file hỏng -> hiển thị Không thể phát video, không crash
        await tester.tap(find.text('Bản ghi Hỏng Codec'));
        await tester.pumpAndSettle();
        expect(find.text('Không thể phát video'), findsOneWidget);
        await tester.tap(find.text('Quay lại'));
        await tester.pumpAndSettle();

        // Kịch bản 13c: Lỗi đọc thư mục dữ liệu khi thư viện trống -> hiển thị Không thể đọc dữ liệu + Thử lại
        await session.logout();
        simulateStorageFailure = true;
        await _signInUser(
          session,
          id: 99,
          username: 'u99',
          displayName: 'Khang',
        );
        await tester.pumpAndSettle();
        expect(find.text('Không thể đọc dữ liệu'), findsOneWidget);

        simulateStorageFailure = false;
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(find.text('Chưa có bản ghi nào'), findsOneWidget);

        // Kiểm tra thêm giao diện Tối + màn hình nhỏ 320x568 không tràn bố cục
        tester.view.physicalSize = const Size(320, 568);
        await settings.setThemeMode(ThemeMode.dark);
        await recording.registerCompletedRecording(
          sourceFilePath: sampleMp4File.path,
          meetingName:
              'Kiểm tra màn hình hẹp 320px chế độ tối với tiêu đề rất dài',
        );
        await tester.pumpWidget(
          SessionScope(
            session: session,
            child: HomeScope(
              home: home,
              recording: recording,
              schedule: schedule,
              notification: notification,
              account: account,
              settings: settings,
              roomSession: roomSession,
              child: MaterialApp(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: ThemeMode.dark,
                home: const HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Kiểm tra màn hình hẹp 320px chế độ tối với tiêu đề rất dài',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}

final class _FakeMediaProbeWithHook implements RecordingMediaProbe {
  const _FakeMediaProbeWithHook(this.onProbe);

  final Future<void> Function() onProbe;

  @override
  Future<RecordingProbeData> probe({
    required String videoPath,
    String? thumbnailOutputPath,
  }) async {
    await onProbe();
    return const RecordingProbeData(
      duration: Duration(seconds: 3),
      width: 640,
      height: 360,
    );
  }
}
