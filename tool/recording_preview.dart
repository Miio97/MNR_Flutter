// Công cụ chạy độc lập để kiểm thử trực tiếp thư viện Bản ghi trên máy ảo Android/thiết bị thực
// với tệp MP4 thật mà không cần khởi động Backend Java.
// Luồng chính lib/main.dart tuyệt đối không sử dụng dữ liệu giả hay điểm vào này.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/recording_controller.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/model/user.dart';
import 'package:mnr_flutter/services/recording_service.dart';
import 'package:mnr_flutter/services/session_service.dart';
import 'package:mnr_flutter/ui/screens/recording_screen.dart';
import 'package:mnr_flutter/ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RecordingPreviewApp());
}

final class _OfflineClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = utf8.encode('{"success":true,"code":"OK"}');
    return http.StreamedResponse(Stream<List<int>>.value(bytes), 200);
  }
}

class RecordingPreviewApp extends StatefulWidget {
  const RecordingPreviewApp({super.key});

  @override
  State<RecordingPreviewApp> createState() => _RecordingPreviewAppState();
}

class _RecordingPreviewAppState extends State<RecordingPreviewApp> {
  late final AppConfig _config;
  late final SessionService _session;
  late final RecordingController _recordingController;
  ThemeMode _themeMode = ThemeMode.light;
  int _currentAccount = 101;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _config = AppConfig();
    _session = SessionService(_config, client: _OfflineClient());
    _recordingController = RecordingController(session: _session);
    unawaited(_signInDemoAccount(101, 'minh_anh', 'Minh Anh'));
  }

  Future<void> _signInDemoAccount(
    int id,
    String username,
    String displayName,
  ) async {
    await _session.start(
      AuthResponse.fromJson({
        'success': true,
        'code': 'OK',
        'user': {'id': id, 'username': username, 'displayName': displayName},
        'token': 'd' * 43,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 8))
            .toIso8601String(),
      }),
      remember: false,
    );
    if (mounted) {
      setState(() {
        _currentAccount = id;
        _ready = true;
      });
    }
  }

  Future<void> _importPickedVideoToLibrary(
    BuildContext messengerContext,
  ) async {
    try {
      final picked = await const SystemRecordingFilePicker().pickMp4Video();
      if (picked == null) return;
      final created = await _recordingController.registerCompletedRecording(
        sourceFilePath: picked.path,
        meetingName: 'Họp kiểm thử thiết bị',
        meetingId: 'r_device_test',
      );
      if (!messengerContext.mounted) return;
      ScaffoldMessenger.of(messengerContext)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã lưu vào thư viện: ${created.fileName}')),
        );
    } on RecordingException catch (e) {
      if (!messengerContext.mounted) return;
      ScaffoldMessenger.of(messengerContext)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  void dispose() {
    _recordingController.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: _session,
      child: MaterialApp(
        title: 'MNR · Kiểm thử Bản ghi',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _themeMode,
        home: Scaffold(
          appBar: AppBar(
            title: Text(
              _currentAccount == 101 ? 'TK 1: Minh Anh' : 'TK 2: Đức Khang',
            ),
            actions: [
              Builder(
                builder: (btnCtx) => IconButton(
                  tooltip: 'Nhập MP4 vào thư viện ứng dụng',
                  onPressed: _ready
                      ? () => _importPickedVideoToLibrary(btnCtx)
                      : null,
                  icon: const Icon(Icons.library_add_outlined),
                ),
              ),
              IconButton(
                tooltip: 'Đổi tài khoản kiểm thử',
                onPressed: _ready
                    ? () {
                        if (_currentAccount == 101) {
                          unawaited(
                            _signInDemoAccount(202, 'duc_khang', 'Đức Khang'),
                          );
                        } else {
                          unawaited(
                            _signInDemoAccount(101, 'minh_anh', 'Minh Anh'),
                          );
                        }
                      }
                    : null,
                icon: const Icon(Icons.switch_account_outlined),
              ),
              IconButton(
                tooltip: 'Đổi Sáng / Tối',
                onPressed: () {
                  setState(() {
                    _themeMode = _themeMode == ThemeMode.light
                        ? ThemeMode.dark
                        : ThemeMode.light;
                  });
                },
                icon: Icon(
                  _themeMode == ThemeMode.light
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                ),
              ),
            ],
          ),
          body: _ready
              ? RecordingScreen(controller: _recordingController)
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}
