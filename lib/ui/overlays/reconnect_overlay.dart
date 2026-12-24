import 'package:material_ui/material_ui.dart';

import '../components/meeting_widgets.dart';
import '../../controller/mock_meeting_controller.dart';

class ReconnectOverlay extends StatelessWidget {
  const ReconnectOverlay(
    this.scenario, {
    super.key,
    required this.onLeave,
    required this.onContinue,
  });
  final Scenario scenario;
  final VoidCallback onLeave, onContinue;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        spacing: 16,
        children: [
          if ([
            Scenario.loading,
            Scenario.reconnecting,
            Scenario.waiting,
          ].contains(scenario))
            const CircularProgressIndicator()
          else
            const Icon(Icons.cloud_off_outlined, size: 48, color: muted),
          label(scenario.label, size: 20, bold: true),
          action(
            scenario == Scenario.disconnected
                ? 'Kết nối lại'
                : 'Tiếp tục xem mẫu',
            onContinue,
            fill: primary,
            color: surface,
          ),
          action('Rời phòng', onLeave),
        ],
      ),
    ),
  );
}
