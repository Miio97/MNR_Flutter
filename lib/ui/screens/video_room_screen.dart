import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../api/meeting_api.dart';
import '../../api/api_exception.dart';
import '../../controller/effect_controller.dart';
import '../../controller/media_controller.dart';
import '../../controller/mock_join_controller.dart';
import '../components/app_button.dart';
import '../components/live_camera.dart';
import '../sheets/meeting_sheet.dart';

Future<void> openVideoRoom(
  BuildContext context,
  EffectController effects, {
  String? initialCode,
}) async {
  effects.activate();
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => VideoRoomScreen(effects, initialCode)),
  );
}

class VideoRoomScreen extends StatefulWidget {
  const VideoRoomScreen(this.effects, this.initialCode, {super.key});
  final EffectController effects;
  final String? initialCode;
  @override
  State<VideoRoomScreen> createState() => _VideoRoomScreenState();
}

class _VideoRoomScreenState extends State<VideoRoomScreen> {
  late final code = TextEditingController(text: widget.initialCode);
  final pin = TextEditingController();
  bool busy = false, leaving = false, closing = false;
  MediaController? media;
  String? error;
  @override
  void dispose() {
    media?.dispose();
    code.dispose();
    pin.dispose();
    super.dispose();
  }

  Future<void> lookup() async {
    final value = MockJoinController.normalize(code.text);
    if (value.isEmpty || (pin.text.isNotEmpty && pin.text.length < 4)) {
      setState(() => error = 'Nhập mã phòng và PIN từ 4 đến 6 chữ số nếu có.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    final session = widget.effects.session!;
    final id = session.user?.id;
    try {
      if (!session.signal.connected) await session.connectSignal();
      if (!session.signal.connected) {
        throw const ApiException('CONNECTION_CLOSED');
      }
      final room = await MeetingApi(session).lookup(value, pin.text);
      if (!mounted || session.user?.id != id) return;
      final controller = MediaController(widget.effects, room: room);
      media = controller;
      controller.addListener(() {
        if (controller.closed && mounted && !leaving && !closing) {
          closing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final route = ModalRoute.of(context);
            if (route == null || !route.isActive) return;
            final nav = Navigator.of(context);
            nav.popUntil((r) => r == route);
            nav.pop();
          });
        }
      });
    } catch (e) {
      error = e is ApiException && e.code == 'CONNECTION_CLOSED'
          ? 'Không kết nối được máy chủ.'
          : 'Không thể mở phòng. Kiểm tra mã phòng, PIN và quyền tham gia.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> exit() async {
    if (leaving) return;
    final m = media;
    if (m == null || m.closed) {
      Navigator.pop(context);
      return;
    }
    String? successor;
    if (m.me?.isHost == true) {
      final others = m.snapshot!.participants.where(
        (p) => p.participantId != m.self,
      );
      if (others.isNotEmpty) {
        successor = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Chuyển chủ phòng và rời đi'),
            children: [
              for (final p in others)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, p.participantId),
                  child: Text(p.displayName),
                ),
            ],
          ),
        );
        if (successor == null || !mounted) return;
      } else {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Đóng phòng khi rời đi?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Ở lại'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Đóng phòng'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
      }
    }
    setState(() => leaving = true);
    final ok = await m.leave(successor: successor);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = media;
    return PopScope(
      canPop: m == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(m?.room?.name ?? 'Phòng video'),
          leading: BackButton(onPressed: exit),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (m == null) ...[
                  const Text(
                    'Dùng mã phòng đang mở trên máy chủ. Bạn có thể xem trước hiệu ứng trước khi phát video.',
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: code,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Mã phòng hoặc liên kết mời',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pin,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'PIN (nếu có)',
                    ),
                  ),
                  if (error != null) Text(error!),
                  const SizedBox(height: 20),
                  AppButton(
                    label: 'Xem trước camera',
                    loading: busy,
                    onPressed: lookup,
                  ),
                ] else ...[
                  LiveCamera(m),
                  ListenableBuilder(
                    listenable: m,
                    builder: (_, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          m.waiting
                              ? 'Đang chờ chủ phòng duyệt…'
                              : m.joined
                              ? 'Phòng video · ${m.snapshot!.participants.length} thành viên'
                              : 'Xem trước · Camera chưa phát vào phòng',
                        ),
                        if (!m.allowed && m.joined)
                          const Text('Nhãn dán đã tắt theo quyền của phòng.'),
                        if (widget.effects.choiceError != null)
                          Text(widget.effects.choiceError!),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => showCameraEffects(context, m),
                          icon: const Icon(Icons.tune),
                          label: const Text('Hiệu ứng camera'),
                        ),
                        if (!m.joined && !m.waiting)
                          AppButton(
                            label: 'Tham gia',
                            loading: m.joining,
                            onPressed: m.canStart
                                ? () => m.enter(pin.text)
                                : null,
                          ),
                        if (m.me?.isHost == true)
                          for (final p in m.snapshot!.participants.where(
                            (p) => p.participantId != m.self,
                          ))
                            SwitchListTile(
                              title: Text(p.displayName),
                              subtitle: const Text('Cho phép nhãn dán'),
                              value: p.stickersAllowed,
                              onChanged: (v) =>
                                  m.setStickers(p.participantId, v),
                            ),
                        if (m.joined || m.waiting)
                          TextButton(
                            onPressed: leaving ? null : exit,
                            child: Text(
                              m.waiting ? 'Hủy yêu cầu' : 'Rời phòng',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
