import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_webrtc/flutter_webrtc.dart'
    show RTCVideoView, RTCVideoViewObjectFit;
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/room_controller.dart';
import '../../services/room_session_service.dart';
import '../components/effect_picker.dart';
import '../../controller/media_controller.dart';
import '../components/participant_item.dart';
import '../../model/participant.dart';
import '../../model/search_text.dart';
import '../components/chat_input.dart';
import '../components/video_tile.dart';
import '../components/meeting_widgets.dart';
import '../dialogs/permission_dialog.dart';
import '../dialogs/screen_share_permission_dialog.dart';
import '../overlays/recording_overlay.dart';
import '../overlays/network_stats_overlay.dart';

part '../dialogs/leave_room_dialog.dart';
part '../dialogs/transfer_host_dialog.dart';
part 'admission_sheet.dart';
part 'chat_sheet.dart';
part 'effect_sheet.dart';
part 'file_sheet.dart';
part 'invite_sheet.dart';
part 'live_recording_sheet.dart';
part 'meeting_settings_sheet.dart';
part 'meeting_tools.dart';
part 'participant_sheet.dart';
part 'reaction_sheet.dart';

class MeetingSheet extends StatefulWidget {
  const MeetingSheet({
    super.key,
    required this.session,
    required this.initial,
    this.onOpenGame,
    this.onAssistant,
    this.onRequestDevice,
    this.onDraw,
  });
  final MockMeetingController session;
  final Panel initial;
  final VoidCallback? onOpenGame;
  final ValueChanged<bool>? onAssistant;
  final ValueChanged<String>? onRequestDevice;
  final ValueChanged<bool>? onDraw;
  @override
  State<MeetingSheet> createState() => _SheetState();
}

class _SheetState extends State<MeetingSheet> {
  MockMeetingController get s => widget.session;
  late Panel page = widget.initial;
  final _parents = <Panel>[];
  final scroll = ScrollController();
  final input = TextEditingController();
  final search = TextEditingController();
  late final rights = {...s.permissions};
  late int effect = s.effect, background = s.background;
  late double intensity = s.intensity;
  late bool unmute = s.allowUnmute;
  String? targetId;
  bool block = false;
  late bool audio = s.shareAudio, appOnly = s.shareAppOnly;
  int category = 0;
  final invited = <int>{};
  String? notice;
  bool busy = false, failed = false;
  void change(VoidCallback edit) => setState(edit);
  void close() => Navigator.pop(context);
  void show(String message, {bool error = false}) {
    if (!mounted) return;
    change(() {
      notice = message;
      failed = error;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> runAction(
    Future<void> Function() action, {
    bool dismiss = false,
  }) async {
    if (busy) return;
    change(() {
      busy = true;
      notice = null;
    });
    try {
      await action();
      if (mounted && dismiss && ModalRoute.of(context)?.isCurrent == true) {
        close();
      }
    } on ApiException catch (e) {
      show(RoomController.errorMessage(e), error: true);
    } catch (_) {
      show('Không thể hoàn tất thao tác. Vui lòng thử lại.', error: true);
    } finally {
      if (mounted) change(() => busy = false);
    }
  }

  // Mỗi lệnh chỉ có một đích. Giữ nguyên danh sách đã xác nhận, kể cả
  // khi có người mới vào hoặc rời phòng trong lúc máy chủ phản hồi.
  void runGroup<T>(
    List<T> targets,
    Future<void> Function(T) send,
    String label,
  ) {
    final session = s.roomSession!;
    final roomId = session.room?.roomId;
    runAction(() async {
      var done = 0;
      ApiException? error;
      for (final target in targets) {
        if (session.phase != RoomSessionPhase.joined ||
            session.room?.roomId != roomId) {
          error = const ApiException('CONNECTION_CLOSED');
          break;
        }
        if (!session.isHost) {
          error = const ApiException('HOST_REQUIRED');
          break;
        }
        try {
          await send(target);
          done++;
        } on ApiException catch (e) {
          error = e;
          if (const {
            'RATE_LIMIT',
            'TIMEOUT',
            'CONNECTION_CLOSED',
            'ROOM_LOCKED',
            'ROOM_FULL',
            'HOST_REQUIRED',
          }.contains(e.code)) {
            break;
          }
        }
      }
      final result = '$label $done/${targets.length} người.';
      show(
        error == null
            ? result
            : '$result ${RoomController.errorMessage(error)}',
        error: error != null,
      );
    });
  }

  void copyRoomCode() {
    final code = s.code;
    if (!s.isLiveRoom) {
      show('Mã mẫu $code · Không sao chép vào thiết bị.');
      return;
    }
    if (code.isEmpty) return;
    runAction(() async {
      await Clipboard.setData(ClipboardData(text: code));
      show('Đã sao chép mã phòng.');
    });
  }

  void setStickers(Participant p, bool allowed) => runAction(
    () => s.roomSession!.setStickers(
      targetParticipantId: p.participantId,
      allowed: allowed,
    ),
  );

  void go(Panel p, {String? memberId}) {
    if (busy || !s.can(p)) return;
    FocusScope.of(context).unfocus();
    if (scroll.hasClients) scroll.jumpTo(0);
    change(() {
      final previous = _parents.indexOf(p);
      if (previous >= 0) {
        _parents.removeRange(previous, _parents.length);
      } else if (page != p) {
        _parents.add(page);
      }
      page = p;
      notice = null;
      targetId = memberId;
      search.clear();
    });
  }

  @override
  void dispose() {
    input.dispose();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: s,
          builder: (_, _) => LayoutBuilder(
            builder: (_, c) {
              final compact = c.maxHeight < 520 || bottom > 0;
              final simpleHeader =
                  compact ||
                  page == Panel.tools ||
                  page == Panel.network ||
                  page == Panel.settings ||
                  (_parents.lastOrNull == Panel.members &&
                      (page == Panel.transfer || page == Panel.remove)) ||
                  page == Panel.share;
              final subtitle = page == Panel.members
                  ? '${s.members.length} người trong cuộc họp${s.isHost && s.hasAdmissionView ? " · ${s.waiting.length} người đang chờ" : ""}'
                  : page.subtitle;
              final (content, footer) = switch (page) {
                Panel.chat => chat(),
                Panel.members => members(),
                Panel.leave ||
                Panel.settings ||
                Panel.waiting ||
                Panel.approve ||
                Panel.rights ||
                Panel.mute ||
                Panel.lock ||
                Panel.transfer ||
                Panel.remove ||
                Panel.end => management(),
                _ => tools(),
              };
              final title = page == Panel.lock && s.locked
                  ? 'Mở khóa phòng'
                  : page.title;
              final host = s.isHost && page.host && page != Panel.waiting;
              return ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    constraints: BoxConstraints(
                      maxHeight: c.maxHeight,
                      maxWidth: 520,
                    ),
                    padding: EdgeInsets.fromLTRB(
                      c.maxWidth < 350 ? 12 : 20,
                      8,
                      c.maxWidth < 350 ? 12 : 20,
                      compact ? 4 : 16,
                    ),
                    decoration: box(const Color(0xfaf5f9f8), 28, surface),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: compact ? 4 : 12,
                      children: [
                        if (!compact)
                          Center(
                            child: Container(
                              width: 32,
                              height: 4,
                              decoration: box(const Color(0xffa4b9b5), 3),
                            ),
                          ),
                        if (c.maxHeight >= 155)
                          Row(
                            children: [
                              if (_parents.isNotEmpty && s.can(_parents.last))
                                IconButton(
                                  tooltip: 'Quay lại',
                                  onPressed: busy
                                      ? null
                                      : () => go(_parents.last),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 21,
                                  ),
                                ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: simpleHeader
                                      ? label(
                                          title,
                                          size: 18,
                                          bold: true,
                                          lines: 1,
                                        )
                                      : badge(
                                          host
                                              ? 'CHỦ PHÒNG'
                                              : 'CÔNG CỤ CUỘC HỌP',
                                          color: host ? gold : mint,
                                          fill: host ? warningTint : tint,
                                        ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Đóng',
                                onPressed: close,
                                icon: Container(
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.center,
                                  decoration: box(surface, 14),
                                  child: glyph('c4b77180'),
                                ),
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          ),
                        if (busy)
                          const LinearProgressIndicator(
                            minHeight: 2,
                            color: mint,
                          ),
                        Flexible(
                          child: SingleChildScrollView(
                            controller: scroll,
                            key: ValueKey(page),
                            padding: const EdgeInsets.only(bottom: 2),
                            child: AbsorbPointer(
                              absorbing: busy,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 12,
                                children: [
                                  if (!simpleHeader) ...[
                                    label(title, size: 24, bold: true),
                                    label(subtitle, color: muted),
                                  ],
                                  if (notice != null)
                                    label(
                                      notice!,
                                      color: failed ? pink : mint,
                                      size: 13,
                                    ),
                                  ...content,
                                  if (footer != null &&
                                      compact &&
                                      page != Panel.chat)
                                    footer,
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (footer != null && (!compact || page == Panel.chat))
                          AbsorbPointer(absorbing: busy, child: footer),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(left: 4, top: 4),
    child: label(title, size: 13, bold: true, color: muted),
  );

  Widget hint(String title, String desc, String icon, {bool warn = false}) =>
      row(
        title,
        desc,
        icon: icon,
        fill: warn ? warningTint : tint,
        color: warn ? gold : mint,
      );
  Widget toggle(
    String title,
    String desc,
    String icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) => row(
    title,
    desc,
    icon: icon,
    end: Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: primary,
      activeThumbColor: surface,
    ),
    tap: () => onChanged(!value),
  );
  Widget primaryButton(
    String text,
    VoidCallback? tap, {
    String? icon,
    bool danger = false,
  }) => action(
    text,
    tap,
    icon: icon,
    color: surface,
    fill: danger ? pink : primary,
  );
  Widget pair(Widget first, String cancel, [VoidCallback? onCancel]) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [first, action(cancel, onCancel ?? close)],
  );
  Widget tabs(List<String> titles, int selected, ValueChanged<int> select) =>
      Row(
        spacing: 8,
        children: [
          for (int i = 0; i < titles.length; i++)
            Expanded(
              child: action(
                titles[i],
                () => select(i),
                fill: i == selected ? tint : surface,
                color: i == selected ? mint : ink,
                size: 13,
              ),
            ),
        ],
      );
  Widget grid(
    List<(String, String, int, VoidCallback)> items, {
    String? selected,
    bool emoji = false,
    bool quick = false,
    Map<String, Widget> iconOverrides = const {},
  }) => LayoutBuilder(
    builder: (_, c) {
      final cols =
          c.maxWidth < 290 ||
              (quick && MediaQuery.textScalerOf(context).scale(12) > 17)
          ? 2
          : 3;
      final cells = Wrap(
        spacing: 8,
        runSpacing: quick ? 2 : 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (text, icon, color, tap) in items)
            SizedBox(
              width: (c.maxWidth - 8 * (cols - 1)) / cols,
              child: InkWell(
                onTap: tap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 6,
                  ),
                  decoration: quick && text != selected
                      ? null
                      : box(surface, 16, text == selected ? mint : line),
                  child: Column(
                    spacing: 8,
                    children: [
                      if (emoji)
                        Text(icon, style: const TextStyle(fontSize: 28))
                      else if (iconOverrides[icon] case final replacement?)
                        SizedBox(
                          height: 38,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: replacement,
                          ),
                        )
                      else
                        iconBox(icon, color),
                      label(
                        text,
                        size: quick ? 13 : 12,
                        bold: quick,
                        align: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
      if (!quick) return cells;
      return Material(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: cells,
        ),
      );
    },
  );
  Widget waitingRow() => row(
    'Quản lý phòng chờ',
    s.hasAdmissionView
        ? 'Có ${s.waiting.length} người đang chờ'
        : s.roomSession?.admissionLoading == true
        ? 'Đang cập nhật…'
        : 'Chưa tải được danh sách',
    icon: '4de1aa2d',
    end: s.hasAdmissionView ? badge('${s.waiting.length}') : null,
    tap: () => go(Panel.waiting),
  );
  Widget? inviteButton({bool secondary = false}) => !s.can(Panel.invite)
      ? null
      : secondary
      ? action('Mời thành viên', () => go(Panel.invite), icon: '2dccef9f')
      : primaryButton(
          'Mời thành viên',
          () => go(Panel.invite),
          icon: '689fbbf2',
        );
}

typedef _Body = (List<Widget>, Widget?);
