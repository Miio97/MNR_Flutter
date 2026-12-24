import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../controller/mock_join_controller.dart';
import '../components/join_layout.dart';
import '../../main.dart';
import 'video_room_screen.dart';

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({
    super.key,
    this.name,
    this.catalog = const {},
    this.initialCode,
  });
  final Map<String, JoinRoom> catalog;
  final String? initialCode;
  final String? name;
  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  late final flow = MockJoinController(catalog: widget.catalog);
  final code = TextEditingController(), pin = TextEditingController();
  Timer? pending;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode;
    if (initial != null) {
      code.text = initial;
      error = flow.lookup(initial);
    }
  }

  bool get atStart =>
      flow.step == JoinStep.code ||
      (widget.initialCode != null &&
          (flow.step == JoinStep.pin ||
              (flow.step == JoinStep.preview && flow.room?.pin == null)));

  @override
  void dispose() {
    pending?.cancel();
    code.dispose();
    pin.dispose();
    super.dispose();
  }

  void back() {
    pending?.cancel();
    FocusScope.of(context).unfocus();
    if (atStart) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = false;
      error = null;
      pin.clear();
      flow.back();
    });
  }

  void verify() {
    if (busy) return;
    FocusScope.of(context).unfocus();
    final isPin = flow.step == JoinStep.pin;
    if (isPin
        ? pin.text.length != flow.room!.pin!.length
        : code.text.trim().isEmpty) {
      setState(
        () => error = isPin
            ? 'Nhập đủ ${flow.room!.pin!.length} chữ số.'
            : 'Vui lòng nhập mã phòng.',
      );
      return;
    }
    final effects = HomeScope.maybeOf(context)?.effects;
    final normalized = MockJoinController.normalize(code.text);
    if (!isPin &&
        effects != null &&
        effects.connected() &&
        (!widget.catalog.containsKey(normalized) ||
            [
              ...HomeScope.of(context).home.activeRooms,
              ...HomeScope.of(context).home.recentRooms,
            ].any((r) => r.code == normalized)) &&
        !MockJoinController.rooms.any((r) => r.code == normalized)) {
      openVideoRoom(context, effects, initialCode: normalized);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    pending = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        busy = false;
        error = isPin ? flow.confirm(pin.text) : flow.lookup(code.text);
        if (isPin) pin.clear();
      });
    });
  }

  Future<void> paste() async {
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (!mounted || flow.step != JoinStep.code || busy) return;
      setState(() {
        error = null;
        if (text == null || text.trim().isEmpty || text.length > 160) {
          error = 'Không có mã hợp lệ trong bộ nhớ tạm.';
        } else {
          code.text = MockJoinController.normalize(text);
        }
      });
    } on PlatformException {
      if (mounted) setState(() => error = 'Không thể đọc bộ nhớ tạm.');
    }
  }

  void enter() {
    pending?.cancel();
    Navigator.pop(context, flow.selection);
  }

  void request() {
    final decision = flow.room!.admission;
    if (!flow.room!.needsApproval) {
      enter();
      return;
    }
    setState(() => flow.step = JoinStep.waiting);
    pending = Timer(const Duration(seconds: 5), () {
      if (decision == Admission.approve) {
        enter();
      } else {
        setState(
          () => error = decision == Admission.reject
              ? 'Chủ phòng đã từ chối yêu cầu.'
              : 'Yêu cầu đã hết hạn.',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<JoinSelection>(
    canPop: atStart,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) back();
    },
    child: switch (flow.step) {
      JoinStep.code => input(false),
      JoinStep.pin => input(true),
      JoinStep.preview => CameraPreviewScreen(
        name: widget.name,
        flow: flow,
        back: back,
        submit: request,
        refresh: (change) => setState(change),
      ),
      JoinStep.waiting => WaitingRoomScreen(
        room: flow.room!,
        error: error,
        back: back,
        leave: () {
          pending?.cancel();
          Navigator.pop(context);
        },
      ),
    },
  );

  Widget input(bool secret) {
    final controller = secret ? pin : code;
    return JoinLayout(
      key: ValueKey(secret),
      back: back,
      icon: secret ? 'lock' : 'code',
      eyebrow: secret ? 'PHÒNG CÓ BẢO MẬT' : 'THAM GIA CUỘC HỌP',
      title: secret ? 'Nhập mã PIN' : 'Nhập mã phòng',
      subtitle: secret
          ? '${flow.room!.title} yêu cầu mã PIN để tham gia.'
          : 'Nhập mã MMR hoặc dán liên kết mời từ chủ phòng.',
      action: secret ? 'Xác nhận' : 'Tiếp tục',
      submit: verify,
      error: error,
      busy: busy,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            secret ? 'Mã PIN · ${flow.room!.pin!.length} chữ số' : 'Mã phòng',
            style: jt(14, FontWeight.w600),
          ),
          gap,
          _CodeField(
            controller: controller,
            pinLength: secret ? flow.room!.pin!.length : null,
            enabled: !busy,
            submit: verify,
            changed: () => setState(() => error = null),
          ),
          gap,
          if (!secret) ...[
            OutlinedButton.icon(
              onPressed: busy ? null : paste,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: emerald,
                side: const BorderSide(color: edge),
                minimumSize: const Size(0, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: asset('copy'),
              label: const Text('Dán mã từ bộ nhớ tạm'),
            ),
            gap,
            note(
              'link',
              'Bạn có liên kết mời?',
              'Dán liên kết được gửi từ chủ phòng.',
            ),
          ] else
            note(
              'info',
              'Mã PIN khác với mã phòng',
              'Nếu chưa có mã PIN, hãy liên hệ với chủ phòng.',
            ),
          gap,
          if (secret)
            Text(
              'PIN mẫu · ${flow.room!.pin}',
              style: jt(12, FontWeight.w400, mutedJoin),
            )
          else ...[
            if (HomeScope.maybeOf(context)?.effects case final effects?)
              OutlinedButton.icon(
                onPressed: () =>
                    openVideoRoom(context, effects, initialCode: code.text),
                icon: const Icon(Icons.video_call_outlined),
                label: const Text('Tham gia phòng video'),
              ),
            Text(
              'Thử với phòng mẫu',
              style: jt(13, FontWeight.w500, mutedJoin),
            ),
            for (final example in [
              MockJoinController.direct,
              MockJoinController.sample,
            ])
              TextButton(
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  foregroundColor: emerald,
                ),
                onPressed: busy
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          code.text = example.code;
                          error = null;
                        });
                      },
                child: Text(
                  '${example.code} · ${example.pin == null ? "Không PIN" : "Có PIN"}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _CodeField extends StatefulWidget {
  const _CodeField({
    required this.controller,
    required this.pinLength,
    required this.enabled,
    required this.submit,
    required this.changed,
  });
  final TextEditingController controller;
  final int? pinLength;
  final bool enabled;
  final VoidCallback submit, changed;
  @override
  State<_CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<_CodeField> {
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.controller.text;
    final count = widget.pinLength ?? 0;
    final boxes = widget.pinLength != null;
    return ListenableBuilder(
      listenable: focus,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          if (boxes)
            ExcludeSemantics(
              child: Row(
                children: [
                  for (int i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: focus.hasFocus && i == value.length
                                ? emerald
                                : edge,
                          ),
                        ),
                        child: Text(
                          i < value.length ? '•' : '·',
                          style: jt(
                            24,
                            FontWeight.w600,
                            i < value.length ? ink : mutedJoin,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Semantics(
            label: boxes ? 'Mã PIN' : 'Mã phòng',
            child: TextField(
              focusNode: focus,
              controller: widget.controller,
              enabled: widget.enabled,
              obscureText: boxes,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: boxes ? TextInputType.number : TextInputType.text,
              inputFormatters: boxes
                  ? [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(count),
                    ]
                  : [LengthLimitingTextInputFormatter(160)],
              showCursor: !boxes,
              style: jt(16, FontWeight.w500, boxes ? Colors.transparent : ink),
              decoration: InputDecoration(
                focusedBorder: boxes ? InputBorder.none : null,
                enabledBorder: boxes
                    ? InputBorder.none
                    : OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: edge),
                      ),
                disabledBorder: boxes ? InputBorder.none : null,
                hintText: boxes ? null : 'MMR-ABCDEFGHJKLMNPQR',
                hintStyle: jt(14, FontWeight.w400, mutedJoin),
                filled: !boxes,
                fillColor: Colors.white,
                border: boxes ? InputBorder.none : const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 12,
                ),
              ),
              onChanged: (_) => widget.changed(),
              onSubmitted: (_) => widget.submit(),
              onTap: () {
                if (boxes) {
                  widget.controller.selection = TextSelection.collapsed(
                    offset: value.length,
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class CameraPreviewScreen extends StatelessWidget {
  const CameraPreviewScreen({
    super.key,
    required this.flow,
    required this.back,
    required this.submit,
    required this.refresh,
    this.name,
  });
  final MockJoinController flow;
  final String? name;
  final VoidCallback back, submit;
  final ValueChanged<VoidCallback> refresh;

  Widget control(
    String tooltip,
    String icon,
    IconData off,
    bool on,
    VoidCallback? tap,
  ) => IconButton(
    tooltip: tooltip,
    style: IconButton.styleFrom(
      backgroundColor: on ? emerald : ink,
      disabledBackgroundColor: Colors.black26,
      minimumSize: const Size.square(52),
    ),
    onPressed: tap,
    icon: on ? asset(icon, 22) : Icon(off, color: Colors.white, size: 22),
  );

  @override
  Widget build(BuildContext context) {
    final display = name?.trim().isNotEmpty == true
        ? name!.trim()
        : 'Nguyễn Minh Anh';
    return JoinLayout(
      back: back,
      eyebrow: 'TRƯỚC KHI THAM GIA',
      title: 'Xem trước camera',
      subtitle:
          '${flow.room!.title} · ${flow.room!.code}\n${flow.room!.host ? "Chủ phòng" : "Thành viên"} · Camera và micro mô phỏng',
      action: flow.room!.host
          ? 'Vào phòng'
          : flow.room!.needsApproval
          ? 'Yêu cầu tham gia'
          : 'Tham gia',
      submit: submit,
      preview: true,
      content: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * .48).clamp(190, 410),
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (flow.camera && flow.front)
                    Image.asset(
                      'assets/images/join_preview.png',
                      fit: BoxFit.cover,
                      alignment:
                          MediaQuery.orientationOf(context) ==
                              Orientation.landscape
                          ? const Alignment(0, -.55)
                          : Alignment.center,
                    )
                  else
                    ColoredBox(
                      color: pale,
                      child: Center(
                        child: flow.camera
                            ? const Text('Camera sau · Ảnh mẫu')
                            : CircleAvatar(
                                radius: 46,
                                backgroundColor: emerald,
                                child: Text(
                                  display.characters.first.toUpperCase(),
                                  style: jt(36, FontWeight.w600, Colors.white),
                                ),
                              ),
                      ),
                    ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 24,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xa6000000),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (flow.camera)
                              asset('video', 16)
                            else
                              const Icon(
                                Icons.videocam_off_outlined,
                                color: Colors.white,
                                size: 16,
                              ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '$display (Bạn)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: jt(12, FontWeight.w500, Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          gap,
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              control(
                flow.mic ? 'Tắt micro' : 'Bật micro',
                'mic',
                Icons.mic_off_outlined,
                flow.mic,
                () => refresh(() => flow.mic = !flow.mic),
              ),
              control(
                flow.camera ? 'Tắt camera' : 'Bật camera',
                'video1',
                Icons.videocam_off_outlined,
                flow.camera,
                () => refresh(() => flow.camera = !flow.camera),
              ),
              control(
                'Đổi camera',
                'switch',
                Icons.cameraswitch,
                true,
                flow.camera
                    ? () => refresh(() => flow.front = !flow.front)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class WaitingRoomScreen extends StatelessWidget {
  const WaitingRoomScreen({
    super.key,
    required this.room,
    required this.back,
    required this.leave,
    this.error,
  });
  final JoinRoom room;
  final String? error;
  final VoidCallback back, leave;
  @override
  Widget build(BuildContext context) => JoinLayout(
    center: true,
    icon: 'clock',
    back: back,
    eyebrow: 'ĐANG CHỜ PHÊ DUYỆT',
    title: 'Bạn đang ở phòng chờ',
    subtitle: error == null
        ? 'Chủ phòng đã nhận yêu cầu. Bạn sẽ tự động vào khi được duyệt.'
        : 'Bạn có thể quay lại hoặc rời phòng chờ.',
    submit: leave,
    action: 'Rời phòng chờ',
    error: error,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cardJoin(
          Column(
            children: [
              infoRow('video116', room.title, room.code),
              const Divider(color: edge),
              infoRow(
                'clock',
                'Chờ chủ phòng duyệt',
                'Mô phỏng phản hồi sau 5 giây',
              ),
            ],
          ),
        ),
        gap,
        if (error == null)
          Container(
            decoration: BoxDecoration(
              color: pale,
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                asset('check', 15),
                const SizedBox(width: 6),
                Text('Đã gửi yêu cầu', style: jt(12, FontWeight.w500, emerald)),
              ],
            ),
          ),
      ],
    ),
  );
}
