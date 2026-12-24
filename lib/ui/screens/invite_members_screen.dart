import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../controller/mock_join_controller.dart';
import '../components/join_layout.dart';

class CreatedRoomScreen extends StatefulWidget {
  const CreatedRoomScreen({super.key, required this.room});
  final JoinRoom room;
  @override
  State<CreatedRoomScreen> createState() => _CreatedRoomScreenState();
}

class _CreatedRoomScreenState extends State<CreatedRoomScreen> {
  JoinRoom get room => widget.room;
  bool invited = false;
  @override
  Widget build(BuildContext context) => JoinLayout(
    back: () => Navigator.pop(context),
    icon: 'check',
    eyebrow: 'PHÒNG MẪU',
    title: 'Tạo phòng thành công',
    subtitle: room.title,
    action: 'Bắt đầu phòng họp',
    submit: () => Navigator.pop(context, true),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cardJoin(infoRow('code117', 'Mã phòng', room.code)),
        gap,
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: emerald,
            minimumSize: const Size(0, 52),
          ),
          icon: asset('people', 23),
          label: const Text('Mời thành viên'),
          onPressed: () async {
            final sent = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => InviteMembersScreen(room: room),
              ),
            );
            if (mounted && sent == true) setState(() => invited = true);
          },
        ),
        if (invited) ...[
          gap,
          Semantics(
            liveRegion: true,
            child: Text(
              'Đã mô phỏng lời mời. Không gửi email thật.',
              style: jt(14, FontWeight.w500, emerald),
            ),
          ),
        ],
      ],
    ),
  );
}

class InviteMembersScreen extends StatefulWidget {
  const InviteMembersScreen({super.key, required this.room});
  final JoinRoom room;
  @override
  State<InviteMembersScreen> createState() => _InviteMembersScreenState();
}

class _InviteMembersScreenState extends State<InviteMembersScreen> {
  final email = TextEditingController();
  String? error, copyStatus;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  void submit() {
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim())) {
      setState(() => error = 'Vui lòng nhập địa chỉ email hợp lệ.');
      return;
    }
    Navigator.pop(context, true);
  }

  Widget copy(String label, String value) => IconButton(
    tooltip: 'Sao chép $label',
    icon: asset('copy117', 19),
    onPressed: () async {
      String message = 'Đã sao chép $label.';
      try {
        await Clipboard.setData(ClipboardData(text: value));
      } on PlatformException {
        message = 'Không thể sao chép $label.';
      }
      if (mounted) setState(() => copyStatus = message);
    },
  );
  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return JoinLayout(
      back: () => Navigator.pop(context),
      icon: 'people',
      eyebrow: 'CHIA SẺ CUỘC HỌP',
      title: 'Mời thành viên',
      subtitle: 'Gửi lời mời hoặc chia sẻ mã phòng cho đồng đội.',
      action: 'Gửi lời mời',
      submit: submit,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardJoin(
            Column(
              children: [
                infoRow(
                  'link',
                  'Liên kết phòng',
                  room.link,
                  trailing: copy('liên kết', 'https://${room.link}'),
                ),
                const Divider(color: edge),
                infoRow(
                  'code117',
                  'Mã phòng',
                  room.code,
                  trailing: copy('mã phòng', room.code),
                ),
              ],
            ),
          ),
          gap,
          if (copyStatus != null)
            Semantics(
              liveRegion: true,
              child: Text(copyStatus!, style: jt(12, FontWeight.w500, emerald)),
            ),
          Text('Địa chỉ email', style: jt(14, FontWeight.w600)),
          smallGap,
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            onSubmitted: (_) => submit(),
            onChanged: (_) {
              if (error != null) setState(() => error = null);
            },
            decoration: InputDecoration(
              errorText: error,
              filled: true,
              fillColor: Colors.white,
              hintText: 'Nhập email người được mời',
              hintStyle: jt(14, FontWeight.w400, mutedJoin),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: edge),
              ),
            ),
          ),
          gap,
          note(
            'shield',
            'Quyền tham gia',
            'Chủ phòng sẽ duyệt khi thành viên yêu cầu vào.',
          ),
          gap,
          Text(
            'Bản mẫu · Không gửi email thật.',
            style: jt(12, FontWeight.w400, mutedJoin),
          ),
        ],
      ),
    );
  }
}
