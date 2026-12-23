import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'services/session_service.dart';
import 'ui/screens/login_screen.dart';
import 'ui/theme/app_colors.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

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

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  late final SessionService session;

  @override
  void initState() {
    super.initState();
    session = SessionService(AppConfig());
    WidgetsBinding.instance.addObserver(this);
    unawaited(session.restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      session.setForeground(state == AppLifecycleState.resumed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: session,
      child: MaterialApp(
        title: AppConfig.name,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            primary: AppColors.primary,
            error: AppColors.error,
          ),
          scaffoldBackgroundColor: AppColors.background,
          fontFamily: 'Plus Jakarta Sans',
        ),
        home: Builder(
          builder: (context) => LoginScreen(session: SessionScope.of(context)),
        ),
      ),
    );
  }
}
