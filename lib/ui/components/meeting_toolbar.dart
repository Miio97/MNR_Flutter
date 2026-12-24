import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../controller/mock_meeting_controller.dart';
import 'meeting_widgets.dart';

class MeetingToolbar extends StatelessWidget {
  const MeetingToolbar({
    super.key,
    required this.mic,
    required this.camera,
    required this.onMic,
    required this.onCamera,
    required this.open,
    required this.wide,
  });
  final bool mic, camera, wide;
  final VoidCallback onMic, onCamera;
  final ValueChanged<Panel> open;
  @override
  Widget build(BuildContext context) {
    Widget button(
      String title,
      String icon,
      VoidCallback tap, {
      bool? active,
      bool leave = false,
    }) => Expanded(
      child: Semantics(
        button: true,
        toggled: active,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: tap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: box(
                  leave
                      ? pink
                      : switch (active) {
                          true => const Color(0xc8bcf2de),
                          false => const Color(0xd6ffe6e9),
                          null => const Color(0xa6ffffff),
                        },
                  16,
                  const Color(0xc0ffffff),
                ),
                child: active == false
                    ? Icon(
                        title == 'Micrô'
                            ? Icons.mic_off_outlined
                            : Icons.videocam_off_outlined,
                        size: 19,
                        color: pink,
                      )
                    : glyph(
                        icon,
                        20,
                        leave
                            ? surface
                            : active == true
                            ? mint
                            : ink,
                      ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, style: type(10, ink, FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
    const radius = BorderRadius.all(Radius.circular(28));
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x2119473f),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x1019473f),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: wide ? 68 : 78,
            constraints: BoxConstraints(maxWidth: wide ? 350 : 460),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: const Color(0xe6ffffff), width: 1.4),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xe6ffffff),
                  Color(0xbfe2f6ef),
                  Color(0xcdecf5fb),
                  Color(0xddffffff),
                ],
                stops: [0, .38, .76, 1],
              ),
            ),
            child: Row(
              children: [
                button('Micrô', 'fa12d9bd', onMic, active: mic),
                button('Camera', '73f3c687', onCamera, active: camera),
                button('Thành viên', '3b389fbb', () => open(Panel.members)),
                button('Thêm', '11d31763', () => open(Panel.tools)),
                button(
                  'Rời phòng',
                  '4e89ea9a',
                  () => open(Panel.leave),
                  leave: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
