import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api/notification_api.dart';
import 'config.dart';
import 'controller/account_controller.dart';
import 'controller/home_controller.dart';
import 'controller/effect_controller.dart';
import 'controller/notification_controller.dart';
import 'controller/recording_controller.dart';
import 'controller/schedule_controller.dart';
import 'controller/settings_controller.dart';
import 'services/avatar_cache_service.dart';
import 'services/background_notification_worker.dart';
import 'services/local_notification_service.dart';
import 'services/room_session_service.dart';
import 'services/session_service.dart';
import 'ui/overlays/in_app_notification_banner.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/meeting_entry.dart';
import 'ui/screens/notification_screen.dart';
import 'ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.createSession});

  // Tests supply a session with an in-memory HTTP client.
  final SessionService Function(AppConfig)? createSession;

  @override
  State<MainApp> createState() => _MainAppState();
}

class SessionScope extends InheritedNotifier<SessionService> {
  const SessionScope({
    super.key,
    required SessionService session,
    required super.child,
  }) : super(notifier: session);

  static SessionService of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

/// Cung cấp các controller của Trang chủ và Cài đặt cho cây widget mà không cần gói ngoài.
class HomeScope extends InheritedWidget {
  const HomeScope({
    super.key,
    required this.home,
    this.effects,
    this.recording,
    required this.schedule,
    required this.notification,
    this.openNotifications,
    required this.account,
    required this.settings,
    required this.roomSession,
    required super.child,
  });

  final HomeController home;
  final EffectController? effects;
  final RecordingController? recording;
  final ScheduleController schedule;
  final NotificationController notification;
  final VoidCallback? openNotifications;
  final AccountController account;
  final SettingsController settings;
  final RoomSessionService roomSession;

  static HomeScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeScope>()!;

  static HomeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeScope>();

  @override
  bool updateShouldNotify(HomeScope oldWidget) =>
      home != oldWidget.home ||
      effects != oldWidget.effects ||
      recording != oldWidget.recording ||
      schedule != oldWidget.schedule ||
      notification != oldWidget.notification ||
      openNotifications != oldWidget.openNotifications ||
      account != oldWidget.account ||
      settings != oldWidget.settings ||
      roomSession != oldWidget.roomSession;
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  int? _previousUser;
  late final AppConfig config;
  late final SessionService session;
  late final AvatarCacheService avatarCache;
  late final LocalNotificationService localNotifications;
  late final HomeController homeController;
  late final EffectController effectController;
  late final RecordingController recordingController;
  late final ScheduleController scheduleController;
  late final AccountController accountController;
  late final NotificationController notificationController;
  late final SettingsController settingsController;
  late final RoomSessionService roomSessionService;

  late final StreamSubscription<String?> _notificationTapSub;
  late final StreamSubscription<InboxItem> _incomingAlertSub;
  OverlayEntry? _bannerEntry;
  String? _pendingInvite;
  bool _pendingOpenNotifications = false;
  bool _notificationsRouteOpen = false;

  @override
  void initState() {
    super.initState();
    config = AppConfig();
    session = widget.createSession?.call(config) ?? SessionService(config);
    _previousUser = session.user?.id;
    session.addListener(_checkSession);
    avatarCache = AvatarCacheService(config);
    localNotifications = LocalNotificationService();
    homeController = HomeController(session: session);
    effectController = EffectController(session);
    recordingController = RecordingController(session: session);
    scheduleController = ScheduleController(session: session);
    accountController = AccountController(
      session: session,
      avatarCache: avatarCache,
    );
    notificationController = NotificationController(
      session: session,
      localNotifications: localNotifications,
      scheduleController: scheduleController,
      config: config,
      onAvatarVersionChanged: (version) {
        if (version != null && version != accountController.avatarVersion) {
          unawaited(accountController.refreshAvatar());
        }
      },
    );
    settingsController = SettingsController(session: session);
    roomSessionService = RoomSessionService(session: session);
    _notificationTapSub = localNotifications.taps.listen((_) {
      _requestOpenNotifications();
    });
    _incomingAlertSub = notificationController.incomingAlerts.listen(
      _showInAppPushBanner,
    );

    WidgetsBinding.instance.addObserver(this);
    final initial = Uri.tryParse(
      WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    );
    if (initial != null) _receiveInvite(initial);
    unawaited(_initNotifications());
    unawaited(session.restore());
  }

  Future<void> _initNotifications() async {
    await localNotifications.initialize();
    await BackgroundNotificationWorker.initialize();
    if (!mounted) return;
    if (localNotifications.consumePendingLaunchOpen()) {
      _requestOpenNotifications();
    }
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    _receiveInvite(routeInformation.uri);
    // Không chuyển URL bên ngoài thành tên route của MaterialApp.
    return true;
  }

  void _receiveInvite(Uri uri) {
    final code = config.inviteCode(uri);
    if (code == null) return;
    _pendingInvite = code;
    if (session.signedIn) _scheduleInvite();
  }

  void _scheduleInvite() {
    final userId = session.user?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigator.currentState;
      final code = _pendingInvite;
      if (!mounted ||
          navigator == null ||
          code == null ||
          session.user?.id != userId ||
          !session.signedIn) {
        return;
      }
      _pendingInvite = null;
      _dismissBanner();
      unawaited(openRealJoinFlow(navigator.context, initialCode: code));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _requestOpenNotifications() {
    if (!session.signedIn) {
      _pendingOpenNotifications = true;
      return;
    }
    _openNotificationScreen();
  }

  void _openNotificationScreen() {
    _dismissBanner();
    final navigator = _navigator.currentState;
    if (navigator == null || _notificationsRouteOpen) return;
    _notificationsRouteOpen = true;
    unawaited(
      navigator
          .push<void>(
            MaterialPageRoute<void>(builder: (_) => const NotificationScreen()),
          )
          .whenComplete(() {
            _notificationsRouteOpen = false;
          }),
    );
  }

  void _showInAppPushBanner(InboxItem item) {
    if (!mounted || !session.signedIn || _notificationsRouteOpen) return;
    final overlay = _navigator.currentState?.overlay;
    if (overlay == null) return;
    _dismissBanner();
    final entry = OverlayEntry(
      builder: (_) => InAppNotificationBanner(
        item: item,
        onTap: _openNotificationScreen,
        onDismiss: _dismissBanner,
      ),
    );
    _bannerEntry = entry;
    overlay.insert(entry);
  }

  void _dismissBanner() {
    _bannerEntry?.remove();
    _bannerEntry = null;
  }

  // A pushed profile, form or dialog can outlive the signed-in home widget.
  void _checkSession() {
    final previous = _previousUser;
    final current = session.user?.id;
    _previousUser = current;
    if (previous == current) return;
    if (previous != null) {
      _dismissBanner();
      _pendingInvite = null;
    }
    if (current != null && _pendingInvite != null) _scheduleInvite();
    if (previous == null && !_pendingOpenNotifications) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || session.user?.id != current) return;
      if (previous != null) {
        _navigator.currentState?.popUntil((route) => route.isFirst);
      }
      if (current != null && _pendingOpenNotifications) {
        _pendingOpenNotifications = false;
        _openNotificationScreen();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      session.setForeground(state == AppLifecycleState.resumed);
      if (state == AppLifecycleState.resumed && session.signedIn) {
        unawaited(recordingController.refresh());
      }
    }
  }

  @override
  void dispose() {
    _dismissBanner();
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_checkSession);
    roomSessionService.dispose();
    unawaited(_notificationTapSub.cancel());
    unawaited(_incomingAlertSub.cancel());
    settingsController.dispose();
    notificationController.dispose();
    accountController.dispose();
    scheduleController.dispose();
    recordingController.dispose();
    effectController.dispose();
    homeController.dispose();
    localNotifications.dispose();
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: session,
      child: HomeScope(
        home: homeController,
        effects: effectController,
        recording: recordingController,
        schedule: scheduleController,
        notification: notificationController,
        openNotifications: _openNotificationScreen,
        account: accountController,
        settings: settingsController,
        roomSession: roomSessionService,
        child: ListenableBuilder(
          listenable: settingsController,
          builder: (context, _) {
            return MaterialApp(
              navigatorKey: _navigator,
              title: AppConfig.name,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: settingsController.themeMode,
              home: Builder(
                builder: (context) {
                  final activeSession = SessionScope.of(context);
                  return activeSession.signedIn
                      ? const HomeScreen()
                      : LoginScreen(session: activeSession);
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
