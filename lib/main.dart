import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'services/session_service.dart';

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
        theme: ThemeData(colorSchemeSeed: const Color(0xFF6655DB)),
        darkTheme: ThemeData(
          brightness: Brightness.dark,
          colorSchemeSeed: const Color(0xFF6655DB),
        ),
        home: const Scaffold(body: Center(child: _AppTitle())),
      ),
    );
  }
}

class _AppTitle extends StatelessWidget {
  const _AppTitle();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.videocam_rounded,
          size: 64,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(AppConfig.name, style: theme.textTheme.headlineSmall),
      ],
    );
  }
}
