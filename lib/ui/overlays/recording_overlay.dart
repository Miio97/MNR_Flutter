import 'package:material_ui/material_ui.dart';

import '../components/meeting_widgets.dart';

class RecordingOverlay extends StatelessWidget {
  const RecordingOverlay({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: SizedBox(
      height: 48,
      child: Center(
        widthFactor: 1,
        child: badge('● Ghi hình mẫu', color: pink, fill: dangerTint),
      ),
    ),
  );
}
