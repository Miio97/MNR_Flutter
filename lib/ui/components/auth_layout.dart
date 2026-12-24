import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.showBack = true,
    this.busy = false,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;
  final bool busy;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 360;
    final top = (size.height * .136).clamp(86.0, 120.0);
    final inset = MediaQuery.paddingOf(context).top;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, compact, (top - inset).clamp(64.0, 120.0)),
        child,
        const SizedBox(height: 16),
        if (footer != null) ...[const Spacer(), footer!],
        const SizedBox(height: 24),
      ],
    );
    return Theme(
      data: AppTheme.light,
      child: PopScope(
        canPop: !busy,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
          ),
          child: Scaffold(
            backgroundColor: AppColors.background,
            body: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: CustomPaint(
                painter: const _HeaderPainter(),
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: CustomScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 20 : 24,
                            ),
                            sliver: SliverFillRemaining(
                              hasScrollBody: false,
                              child: content,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool compact, double topSpace) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: topSpace,
        child: showBack
            ? Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Quay lại',
                  onPressed: busy ? null : () => Navigator.maybePop(context),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xDEFFFFFF),
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.border),
                    fixedSize: const Size.square(42),
                  ),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
                ),
              )
            : null,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: compact ? 42 : 48,
          height: compact ? 42 : 48,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFC7F9E2), Color(0xFFE5FAF2)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 23, color: AppColors.primary),
        ),
      ),
      SizedBox(height: compact ? 7 : 10),
      const Text(
        'MINIMEETING',
        style: TextStyle(
          fontSize: 11.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: .45,
          color: AppColors.primary,
        ),
      ),
      SizedBox(height: compact ? 5 : 8),
      Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(
            fontSize: compact ? 24 : 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -.85,
            height: 1.28,
            color: AppColors.ink,
          ),
        ),
      ),
      SizedBox(height: compact ? 5 : 8),
      Text(
        subtitle,
        style: TextStyle(
          color: AppColors.muted,
          fontSize: compact ? 13 : 14.5,
          letterSpacing: .05,
          height: 1.5,
        ),
      ),
      SizedBox(height: compact ? 8 : 14),
    ],
  );
}

class AuthLink extends StatelessWidget {
  const AuthLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: AppColors.primary,
      disabledForegroundColor: AppColors.muted,
      textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 14,
        letterSpacing: 0,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class AuthNotice extends StatelessWidget {
  const AuthNotice({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEBEC),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.error,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _HeaderPainter extends CustomPainter {
  const _HeaderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width.clamp(0.0, 540.0);
    canvas.save();
    canvas.translate((size.width - width) / 2, 0);
    canvas.scale(width / 390);
    final glow = Paint()
      ..shader =
          const RadialGradient(colors: [Color(0xFFDEEFEE), Color(0x00DEEFEE)])
              .createShader(
                Rect.fromCircle(center: const Offset(187, 203), radius: 175),
              );
    canvas.drawCircle(const Offset(121, 94), 239, glow);
    canvas.drawCircle(
      const Offset(384, 184),
      170,
      Paint()
        ..shader =
            const RadialGradient(colors: [Color(0xFFD9F4E9), Color(0x00D9F4E9)])
                .createShader(
                  Rect.fromCircle(center: const Offset(384, 184), radius: 170),
                ),
    );
    canvas.translate(345, 27);
    canvas.rotate(-.52);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..color = const Color(0x1860B79E);
    for (var i = 0; i < 4; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(i * 5, 0),
          width: 278 - i * 13,
          height: 202 - i * 6,
        ),
        line,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeaderPainter oldDelegate) => false;
}
