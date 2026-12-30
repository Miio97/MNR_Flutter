import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/assistant_controller.dart';

Future<bool> confirmAudioSwitch(
  BuildContext context, {
  bool openingMic = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          openingMic ? 'Về trực tiếp để bật micro?' : 'Micro đang bật',
        ),
        content: Text(
          openingMic ? 'Nghe bù sẽ dừng trước khi mở micro.' : 'Micro sẽ tiếp tục truyền giọng nói của bạn. Hãy dùng tai nghe để tránh tiếng vọng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(openingMic ? 'Về trực tiếp' : 'Tiếp tục'),
          ),
        ],
      ),
    ) ??
    false;

class AssistantSheet extends StatefulWidget {
  const AssistantSheet(
    this.assistant, {
    super.key,
    this.replay = false,
    this.questions = false,
  });
  final AssistantController assistant;
  final bool replay, questions;
  @override
  State<AssistantSheet> createState() => _Sheet();
}

class _Sheet extends State<AssistantSheet> {
  AssistantController get a => widget.assistant;
  late bool questions = widget.questions;
  double? drag, absence;
  bool changing = false;
  void save() => unawaited(a.save());
  @override
  Widget build(BuildContext context) {
    final view = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: view.viewInsets.bottom),
      child: SizedBox(
        height: view.size.height * .86,
        child: ListenableBuilder(
          listenable: Listenable.merge([a, a.audio]),
          builder: (context, _) {
            final title = widget.replay
                ? 'Nghe bù'
                : questions
                ? 'Câu hỏi trong chat'
                : 'Trợ lý cuộc họp';
            return Column(
              children: [
                ListTile(
                  title: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  leading: questions && !widget.questions
                      ? BackButton(
                          onPressed: () => setState(() => questions = false),
                        )
                      : null,
                  trailing: CloseButton(
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: !a.loaded || a.ended
                      ? Center(
                          child: Text(
                            a.ended ? 'Đã kết thúc phiên' : 'Đang tải…',
                          ),
                        )
                      : ListView(
                          key: ValueKey(title),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                          children: widget.replay
                              ? _replay()
                              : questions
                              ? _questions()
                              : _settings(),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget option(
    String title,
    bool value,
    ValueChanged<bool> change, {
    String? hint,
    bool enabled = true,
  }) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: hint == null ? null : Text(hint),
    value: value,
    onChanged: enabled
        ? (v) {
            change(v);
            save();
          }
        : null,
  );

  List<Widget> _settings() {
    final s = a.settings;
    final voice = switch (a.audio.voice) {
      'loading' => 'Đang chuẩn bị mô hình…',
      'initializing' => 'Đang khởi tạo…',
      'active' => 'Đang nhận diện',
      'hot' => 'Tạm dừng do máy nóng',
      'error' => 'Không thể khởi tạo. Tắt rồi bật để thử lại.',
      _ =>
        s.names || s.share
            ? 'Chờ nguồn âm thanh'
            : 'Hãy bật gọi tên hoặc nhắc chia sẻ',
    };
    return [
      option(
        'Nhận diện giọng nói',
        s.speech,
        (v) => s.speech = v,
        enabled: a.audio.supported,
        hint: a.audio.supported
            ? 'Vosk xử lý tiếng Việt trên máy từ âm thanh phòng và micro đang phát. Không lưu lời nói hay bản chép. ${s.speech ? voice : ""}'
            : 'Chỉ hỗ trợ Android.',
      ),
      option(
        'Thông báo khi được gọi tên',
        s.names,
        (v) => s.names = v,
        hint: 'Trong chat và lời nói nếu đã bật nhận diện.',
      ),
      TextFormField(
        initialValue: s.aliases,
        maxLength: 180,
        decoration: const InputDecoration(
          labelText: 'Bí danh',
          hintText: 'Học, Khoa, trưởng nhóm',
          border: OutlineInputBorder(),
        ),
        onChanged: (v) {
          s.aliases = v;
          save();
        },
      ),
      option(
        'Âm báo khi được gọi tên',
        s.sound,
        (v) => s.sound = v,
        enabled: s.names,
      ),
      option(
        'Tổng hợp câu hỏi',
        s.questions,
        (v) => s.questions = v,
        hint: 'Tối đa 50 câu hỏi mới, chỉ trong phiên này.',
      ),
      if (s.questions)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.help_outline),
          title: Text('Câu hỏi chưa xử lý (${a.inbox.items.length})'),
          subtitle: a.hidden ? const Text('Đang ẩn thông báo') : null,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => setState(() => questions = true),
        ),
      option(
        'Nhắc chia sẻ màn hình',
        s.share,
        (v) => s.share = v,
        hint: 'Chỉ đề xuất. Bạn quyết định khi nào bắt đầu chia sẻ.',
      ),
      const Divider(),
      const Text(
        'Các lựa chọn dưới đây chỉ dùng hình ảnh khi bạn đã bật camera.',
      ),
      option(
        'Giơ tay bằng cử chỉ',
        s.gesture,
        (v) => s.gesture = v,
        enabled: a.audio.supported,
        hint:
            'Xòe lòng bàn tay 1 giây. Hạ tự động sau 5 giây nếu trợ lý đã giơ.',
      ),
      option(
        'Bảo vệ camera',
        s.privacy,
        (v) => s.privacy = v,
        enabled: a.audio.supported,
        hint:
            'Tắt camera khi không thấy khuôn mặt. Bạn có 5 giây để giữ camera.',
      ),
      if (s.privacy) ...[
        Text('Thời gian vắng mặt · ${absence?.round() ?? s.absence} giây'),
        Slider(
          min: 6,
          max: 120,
          divisions: 114,
          value: absence ?? s.absence.toDouble(),
          onChanged: (v) => setState(() => absence = v),
          onChangeEnd: (v) {
            absence = null;
            s.absence = v.round();
            a.keep();
            save();
          },
        ),
      ],
    ];
  }

  List<Widget> _questions() => [
    if (a.hidden)
      TextButton(
        onPressed: () => a.hide(null),
        child: const Text('Hiện lại thông báo'),
      )
    else
      Wrap(
        spacing: 8,
        children: [
          for (final m in [5, 15, 30, 0])
            ActionChip(
              label: Text(m == 0 ? 'Ẩn đến khi rời phòng' : 'Ẩn $m phút'),
              onPressed: () => a.hide(m),
            ),
        ],
      ),
    if (a.inbox.items.isEmpty)
      const Padding(
        padding: EdgeInsets.all(20),
        child: Text('Chưa có câu hỏi cần xử lý.'),
      ),
    for (final q in a.inbox.items.reversed)
      Card(
        key: ValueKey(q.id),
        child: Column(
          children: [
            ListTile(
              title: Text(q.displayName),
              subtitle: Text(
                q.content,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => Navigator.pop(context, q.id),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => a.resolve(q.id),
                  child: const Text('Đã trả lời'),
                ),
                TextButton(
                  onPressed: () => a.resolve(q.id),
                  child: const Text('Bỏ qua'),
                ),
              ],
            ),
          ],
        ),
      ),
  ];

  String time(num ms) {
    final n = ms ~/ 1000;
    return '${(n ~/ 60).toString().padLeft(2, "0")}:${(n % 60).toString().padLeft(2, "0")}';
  }

  Future<void> _play([int? at]) async {
    final x = a.audio;
    if (!x.replay && a.media.micEnabled && !await confirmAudioSwitch(context)) {
      return;
    }
    if (!mounted || a.ended || !a.allowed || !x.online || x.length == 0) return;
    if (at != null) x.control('seek', at.clamp(0, x.length));
    if (!x.replay) x.control('play');
  }

  List<Widget> _replay() {
    final x = a.audio;
    final pos = (drag ?? x.cursor.toDouble()).clamp(0.0, x.length.toDouble());
    final ready = a.allowed && x.online && x.length > 0;
    return [
      const Text(
        'Chỉ lưu âm thanh từ người khác và âm thanh chia sẻ trong RAM tối đa 10 phút. Không tạo bản ghi. Rời phòng hoặc bị thu hồi quyền sẽ xóa ngay.',
      ),
      if (!x.supported)
        const Text('Nghe bù hiện hỗ trợ Android.')
      else ...[
        if (a.room.isHost)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cho phép cả phòng nghe bù'),
            value: a.allowed,
            onChanged: !a.verified || changing || a.recording?.busy != false
                ? null
                : (v) async {
                    setState(() => changing = true);
                    await a.policy(v);
                    if (mounted) setState(() => changing = false);
                  },
          ),
        if (!a.verified)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chưa xác nhận được quyền nghe bù.'),
            trailing: TextButton(
              onPressed: a.recording?.busy == false
                  ? () => a.recording?.sync()
                  : null,
              child: const Text('Thử lại'),
            ),
          )
        else if (!a.allowed)
          const Text('Chủ phòng chưa cho phép nghe bù.'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lưu tạm trên máy này'),
          value: a.record,
          subtitle: const Text(
            'Tắt để ngừng thu. Dùng Xóa ngay để bỏ phần đã lưu.',
          ),
          onChanged: a.allowed ? a.store : null,
        ),
        if (x.error case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (a.allowed) ...[
          const Divider(),
          Text(
            x.replay
                ? (x.playing ? 'Đang nghe lại' : 'Đã tạm dừng')
                : 'Đang nghe trực tiếp',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${time(pos)} / ${time(x.length)}   ·   Còn ${time(x.length - pos)}',
          ),
          if (x.gaps > 0) Text('Có ${x.gaps} đoạn gián đoạn'),
          Slider(
            max: x.length > 0 ? x.length.toDouble() : 1,
            value: pos,
            onChanged: ready ? (v) => setState(() => drag = v) : null,
            onChangeEnd: (v) {
              setState(() => drag = null);
              _play(v.toInt());
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              IconButton(
                tooltip: 'Lùi 10 giây',
                onPressed: ready ? () => _play(x.cursor - 10000) : null,
                icon: const Icon(Icons.replay_10),
              ),
              IconButton.filled(
                tooltip: x.playing ? 'Tạm dừng' : 'Phát',
                onPressed: !ready
                    ? null
                    : x.playing
                    ? () => x.control('pause')
                    : () async {
                        if (x.replay) {
                          x.control('play');
                        } else {
                          await _play();
                        }
                      },
                icon: Icon(x.playing ? Icons.pause : Icons.play_arrow),
              ),
              IconButton(
                tooltip: 'Tiến 10 giây',
                onPressed: ready ? () => _play(x.cursor + 10000) : null,
                icon: const Icon(Icons.forward_10),
              ),
              TextButton(
                onPressed: x.replay ? () => x.control('live') : null,
                child: const Text('Về trực tiếp'),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final v in [1, 1.25, 1.5, 2, 2.5, 3])
                ChoiceChip(
                  label: Text('$v×'),
                  selected: x.speed == v,
                  onSelected: (_) => x.control('speed', v),
                ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.volume_up),
              Expanded(
                child: Slider(
                  value: x.volume,
                  onChanged: (v) => x.control('volume', v),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rút ngắn khoảng lặng'),
            value: x.skip,
            onChanged: (v) => x.control('skip', v ? 1 : 0),
          ),
        ],
        OutlinedButton.icon(
          onPressed: x.length > 0 || a.record ? a.erase : null,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Xóa ngay'),
        ),
        if (ready)
          for (final m in x.marks.reversed)
            ListTile(
              title: Text(m.label),
              trailing: Text(time(m.offset)),
              onTap: () => _play(m.offset - 10000),
            ),
      ],
    ];
  }
}
