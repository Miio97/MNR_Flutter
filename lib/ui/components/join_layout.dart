import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

const emerald = Color(0xff047857),
    ink = Color(0xff111827),
    mutedJoin = Color(0xff5c708d),
    pale = Color(0xffd1fae5),
    edge = Color(0xffdae8e4);
TextStyle jt([
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = ink,
]) => TextStyle(
  fontFamily: 'Be Vietnam Pro',
  fontSize: size,
  height: size >= 24 ? 1.3 : 1.5,
  letterSpacing: size >= 24 ? -.7 : 0,
  fontWeight: weight,
  color: color,
);
Widget asset(String name, [double size = 18]) => Image.asset(
  'assets/icons/join_$name.png',
  width: size,
  height: size,
  excludeFromSemantics: true,
);
Widget frost(Widget icon, [double size = 48]) => Container(
  width: size,
  height: size,
  alignment: Alignment.center,
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [pale, Colors.white],
    ),
    borderRadius: BorderRadius.circular(size * .32),
    border: Border.all(color: Colors.white),
  ),
  child: icon,
);
Widget cardJoin(Widget child) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  decoration: BoxDecoration(
    color: const Color(0xfff9fbfa),
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: edge),
    boxShadow: const [
      BoxShadow(color: Color(0x1813332b), blurRadius: 18, offset: Offset(0, 9)),
    ],
  ),
  child: child,
);
Widget note(String icon, String title, String subtitle) => Container(
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: pale,
    borderRadius: BorderRadius.circular(14),
  ),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      asset(icon),
      const SizedBox(width: 9),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: jt(14, FontWeight.w500, emerald)),
            Text(subtitle, style: jt(12, FontWeight.w400, mutedJoin)),
          ],
        ),
      ),
    ],
  ),
);
const gap = SizedBox(height: 16);
const smallGap = SizedBox(height: 8);

class JoinLayout extends StatelessWidget {
  const JoinLayout({
    super.key,
    required this.back,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.content,
    required this.action,
    required this.submit,
    this.icon,
    this.center = false,
    this.error,
    this.busy = false,
    this.preview = false,
  });
  final VoidCallback back;
  final VoidCallback? submit;
  final String eyebrow, title, subtitle, action;
  final String? icon, error;
  final Widget content;
  final bool center, busy, preview;
  @override
  Widget build(BuildContext context) {
    final align = center ? TextAlign.center : TextAlign.start;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height && size.width >= 540;
    final header = Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: 'Quay lại',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white70,
              side: const BorderSide(color: edge),
            ),
            onPressed: back,
            icon: asset('back', 22),
          ),
        ),
        if (!wide && icon != null) ...[
          SizedBox(height: center ? 50 : 14),
          Align(
            alignment: center ? Alignment.center : Alignment.centerLeft,
            child: frost(asset(icon!, center ? 38 : 23), center ? 96 : 48),
          ),
          SizedBox(height: center ? 14 : 6),
        ],
        Text(
          eyebrow,
          style: jt(12, FontWeight.w500, emerald),
          textAlign: align,
        ),
        smallGap,
        Text(
          title,
          style: jt(wide ? 24 : 28, FontWeight.w700),
          textAlign: align,
        ),
        smallGap,
        Text(
          subtitle,
          style: jt(14, FontWeight.w400, mutedJoin),
          textAlign: align,
        ),
      ],
    );
    final details = <Widget>[
      content,
      if (error != null) ...[
        gap,
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: jt(14, FontWeight.w500, const Color(0xffb42318)),
          ),
        ),
      ],
      gap,
    ];
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: emerald,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: jt(14, FontWeight.w500),
      ),
      onPressed: busy ? null : submit,
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (preview) ...[
                  ColorFiltered(
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                    child: asset('arrow'),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(action, textAlign: TextAlign.center)),
              ],
            ),
    );
    return Theme(
      data: meetingTheme(),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: const Color(0xfff5f8f7),
          body: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: Stack(
              children: [
                Positioned(
                  right: -190,
                  top: -148,
                  child: Image.asset(
                    'assets/icons/join_glow.png',
                    width: 480,
                    height: 420,
                  ),
                ),
                Positioned(
                  left: -220,
                  top: -128,
                  child: Image.asset(
                    'assets/icons/join_light.png',
                    width: 564,
                    height: 482,
                  ),
                ),
                for (int i = 0; i < 4; i++)
                  Positioned(
                    right: -51 - i * 17.7,
                    top: -19.25 - i * 25,
                    child: Transform.rotate(
                      angle: -.48869,
                      child: Image.asset(
                        'assets/icons/join_ring${i + 1}.png',
                        width: 211 + i * 40.0,
                        height: 132 + i * 30.0,
                      ),
                    ),
                  ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child: header,
                                      ),
                                    ),
                                    smallGap,
                                    button,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 6,
                                child: SingleChildScrollView(
                                  key: ValueKey(eyebrow),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [gap, ...details],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  key: ValueKey(eyebrow),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      header,
                                      SizedBox(height: preview ? 12 : 24),
                                      ...details,
                                    ],
                                  ),
                                ),
                              ),
                              smallGap,
                              button,
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget infoRow(
  String icon,
  String title,
  String subtitle, {
  Widget? trailing,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: Row(
    children: [
      frost(asset(icon), 38),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: jt(14, FontWeight.w500)),
            Text(subtitle, style: jt(12, FontWeight.w400, mutedJoin)),
          ],
        ),
      ),
      ?trailing,
    ],
  ),
);
