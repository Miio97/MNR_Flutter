import 'package:material_ui/material_ui.dart';

import 'controller/mock_meeting_controller.dart';
import 'ui/components/meeting_widgets.dart';
import 'ui/screens/meeting_screen.dart';

void main() => runApp(const MeetingPreview());

class MeetingPreview extends StatelessWidget {
  const MeetingPreview({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: meetingTheme(),
    home: const MeetingChooserScreen(),
  );
}

class MeetingChooserScreen extends StatefulWidget {
  const MeetingChooserScreen({super.key, this.showBack = false});

  final bool showBack;

  @override
  State<MeetingChooserScreen> createState() => _MeetingChooserScreenState();
}

class _MeetingChooserScreenState extends State<MeetingChooserScreen> {
  bool host = true;
  Scenario scenario = Scenario.normal;

  Future<void> open(RoomDemo room) async {
    final result = await Navigator.push<MeetingExit>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MeetingScreen(demo: room, host: host, scenario: scenario),
      ),
    );
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 1),
          content: Text(
            result == MeetingExit.ended
                ? 'Mô phỏng kết thúc cho tất cả'
                : 'Đã rời phòng mẫu',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: meetingTheme(),
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.showBack)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: action(
                        'Quay lại sảnh',
                        () => Navigator.maybePop(context),
                      ),
                    ),
                  ),
                label('Phòng họp mẫu', size: 24, bold: true),
                label(
                  'Dữ liệu cục bộ · Không thu âm, ghi hình hay gửi dữ liệu. Xoay máy để thử bố cục ngang.',
                  size: 13,
                  color: muted,
                ),
                const SizedBox(height: 16),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Chủ phòng')),
                    ButtonSegment(value: false, label: Text('Thành viên')),
                  ],
                  selected: {host},
                  onSelectionChanged: (s) => setState(() => host = s.first),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<Scenario>(
                  initialValue: scenario,
                  isExpanded: true,
                  items: [
                    for (final mode in Scenario.values)
                      DropdownMenuItem(value: mode, child: Text(mode.label)),
                  ],
                  onChanged: (m) => setState(() => scenario = m!),
                ),
                for (final room in RoomDemo.values)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Material(
                      color: surface,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        key: ValueKey(room),
                        leading: avatar(switch (room) {
                          RoomDemo.lesson => 6,
                          RoomDemo.talk => 7,
                          _ => 0,
                        }, room.label),
                        title: label(room.name, bold: true),
                        subtitle: label(room.title, size: 12, color: muted),
                        trailing: const Icon(Icons.chevron_right, color: mint),
                        onTap: () => open(room),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
