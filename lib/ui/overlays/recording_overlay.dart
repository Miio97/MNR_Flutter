import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/live_recording_controller.dart';
import '../components/meeting_widgets.dart';

class LiveRecordingOverlay extends StatelessWidget {
  const LiveRecordingOverlay({
    super.key,
    required this.controller,
    required this.onTap,
  });

  final LiveRecordingController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    if (state == null) return const SizedBox.shrink();
    final requests = controller.isHost ? state.requested.length : 0;
    final count = state.active.length;
    if (!controller.recording &&
        count == 0 &&
        state.paused.isEmpty &&
        requests == 0) {
      return const SizedBox.shrink();
    }
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Center(
          widthFactor: 1,
          child: controller.recording
              ? RecordingTimer(controller, requests: requests)
              : badge(
                  count > 0
                      ? '● $count người đang ghi'
                      : requests > 0
                      ? '$requests yêu cầu ghi'
                      : 'Đã tạm dừng ghi',
                  color: count > 0 ? pink : gold,
                  fill: count > 0 ? dangerTint : warningTint,
                ),
        ),
      ),
    );
  }
}

class RecordingTimer extends StatefulWidget {
  const RecordingTimer(this.controller, {super.key, this.requests = 0});
  final LiveRecordingController controller;
  final int requests;

  @override
  State<RecordingTimer> createState() => _RecordingTimerState();
}

class _RecordingTimerState extends State<RecordingTimer> {
  late final Timer _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!widget.controller.paused) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paused = widget.controller.paused;
    final elapsed = widget.controller.elapsed.toString().split('.').first;
    final requests = widget.requests == 0
        ? ''
        : ' · ${widget.requests} yêu cầu';
    return badge(
      '${paused ? "Ⅱ" : "●"} $elapsed$requests',
      color: paused ? gold : pink,
      fill: paused ? warningTint : dangerTint,
    );
  }
}
