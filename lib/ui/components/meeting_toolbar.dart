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
    this.canShare = true,
    this.sharing = false,
    this.shareBusy = false,
    this.unreadChat = 0,
    this.unreadFiles = 0,
  });

  final bool mic, camera, wide;
  final bool canShare, sharing, shareBusy;
  final VoidCallback onMic, onCamera;
  final ValueChanged<Panel> open;
  final int unreadChat;
  final int unreadFiles;

  @override
  Widget build(BuildContext context) {
    Widget button(
      String title,
      String icon,
      VoidCallback? tap, {
      bool? active,
      Widget? symbol,
      String? tooltip,
      bool leave = false,
      int badgeCount = 0,
    }) => Expanded(
      child: Tooltip(
        message: tooltip ?? title,
        excludeFromSemantics: tooltip == null,
        child: Semantics(
          button: true,
          enabled: tap != null,
          toggled: active,
          child: Opacity(
            opacity: tap == null ? .5 : 1,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: tap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: box(
                            leave
                                ? pink
                                : switch (active) {
                                    true => const Color(0xc8bcf2de),
                                    false => const Color(0xd6ffe6e9),
                                    null => const Color(0xa6ffffff),
                                  },
                            15,
                            const Color(0xc0ffffff),
                          ),
                          child:
                              symbol ??
                              (active == false
                                  ? Icon(
                                      title == 'Micrô'
                                          ? Icons.mic_off_outlined
                                          : Icons.videocam_off_outlined,
                                      size: 19,
                                      color: pink,
                                    )
                                  : glyph(
                                      icon,
                                      19,
                                      leave
                                          ? surface
                                          : active == true
                                          ? mint
                                          : ink,
                                    )),
                        ),
                        if (badgeCount > 0)
                          Positioned(
                            right: -3,
                            top: -3,
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 16,
                                minHeight: 16,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: pink,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: surface, width: 1.5),
                              ),
                              child: Text(
                                badgeCount > 9 ? '9+' : '$badgeCount',
                                style: type(9, surface, FontWeight.w700),
                              ),
                            ),
                          ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(title, style: type(10, ink, FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    const radius = BorderRadius.all(Radius.circular(28));
    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.maxWidth < 330;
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
                constraints: BoxConstraints(maxWidth: wide ? 430 : 490),
                padding: EdgeInsets.symmetric(horizontal: tight ? 2 : 6),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: const Color(0xe6ffffff),
                    width: 1.4,
                  ),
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
                    button(
                      'Chat',
                      '838cb49c',
                      () => open(Panel.chat),
                      badgeCount: unreadChat + unreadFiles,
                    ),
                    button(
                      shareBusy
                          ? 'Đang xử lý'
                          : sharing
                          ? 'Dừng'
                          : 'Chia sẻ',
                      'f92851e4',
                      shareBusy || (!sharing && !canShare)
                          ? null
                          : () => open(Panel.share),
                      active: sharing ? true : null,
                      tooltip: shareBusy
                          ? 'Đang xử lý chia sẻ màn hình'
                          : sharing
                          ? 'Dừng chia sẻ màn hình'
                          : canShare
                          ? 'Chia sẻ màn hình'
                          : 'Bạn chưa có quyền chia sẻ màn hình',
                      symbol: shareBusy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : sharing
                          ? const Icon(
                              Icons.stop_screen_share_outlined,
                              size: 21,
                              color: mint,
                            )
                          : null,
                    ),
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
      },
    );
  }
}
