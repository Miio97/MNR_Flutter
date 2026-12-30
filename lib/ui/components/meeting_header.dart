import 'package:material_ui/material_ui.dart';

import '../../controller/mock_meeting_controller.dart';
import 'meeting_widgets.dart';
import 'network_indicator.dart';
import '../../model/room.dart';

class MeetingHeader extends StatelessWidget {
  const MeetingHeader(this.session, this.open, {super.key, required this.wide});
  final MockMeetingController session;
  final ValueChanged<Panel> open;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final d = session.demo;
    final color = switch (d.type) {
      RoomType.social => const Color(0xffff76b9),
      RoomType.personal => primary,
      RoomType.classroom => const Color(0xffa78bfa),
      RoomType.webinar => const Color(0xfffbbf24),
      _ => const Color(0xff60a5fa),
    };
    Widget chip(String icon, String title, Panel panel, Color color) => InkWell(
      onTap: () => open(panel),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: minTouchTarget,
          minWidth: minTouchTarget,
        ),
        child: Center(
          child: Container(
            decoration: box(surface, 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                glyph(icon, 13, color),
                label(title, size: 10, color: color),
              ],
            ),
          ),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: wide ? 48 : 76),
      child: Row(
        spacing: 6,
        children: [
          Expanded(
            child: InkWell(
              onTap: () => open(Panel.info),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        CircleAvatar(backgroundColor: color, radius: 3),
                        Flexible(
                          child: label(
                            d.label,
                            size: 10,
                            color: muted,
                            bold: true,
                            lines: 1,
                          ),
                        ),
                        Flexible(
                          fit: FlexFit.loose,
                          child: label(
                            '·  ${d.time}',
                            size: 10,
                            color: muted,
                            lines: 1,
                          ),
                        ),
                      ],
                    ),
                    label(
                      session.title,
                      size: 18,
                      bold: true,
                      lines: wide ? 1 : 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (session.locked)
            const Icon(Icons.lock_outline, color: gold, size: 16),
          if (session.liveMedia != null)
            Tooltip(
              message: session.liveMedia!.speakerphoneOn
                  ? 'Đang bật loa ngoài'
                  : 'Đang dùng loa thoại / tai nghe',
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: session.liveMedia!.toggleSpeakerphone,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: minTouchTarget,
                    minWidth: 38,
                  ),
                  child: Center(
                    child: Container(
                      decoration: box(surface, 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Icon(
                        session.liveMedia!.speakerphoneOn
                            ? Icons.volume_up_rounded
                            : Icons.hearing_rounded,
                        size: 15,
                        color: session.liveMedia!.speakerphoneOn ? mint : ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (session.isLiveRoom &&
              session.isHost &&
              session.waiting.isNotEmpty)
            Tooltip(
              message: '${session.waiting.length} người đang chờ',
              child: chip(
                '4de1aa2d',
                '${session.waiting.length}',
                Panel.approve,
                gold,
              ),
            ),
          NetworkIndicator(
            stats: session.liveMedia?.monitor?.linkStats,
            onTap: () => open(Panel.network),
          ),
          Tooltip(
            message: 'Danh sách thành viên',
            child: chip(
              'd07190e9',
              '${session.members.length}',
              Panel.members,
              ink,
            ),
          ),
        ],
      ),
    );
  }
}
