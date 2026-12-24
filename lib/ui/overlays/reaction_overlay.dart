import 'package:material_ui/material_ui.dart';

import '../components/meeting_widgets.dart';

class ReactionOverlay extends StatelessWidget {
  const ReactionOverlay(this.reaction, this.stickerIcon, {super.key});
  final String reaction;
  final String? stickerIcon;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (stickerIcon != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: box(),
              child: glyph(stickerIcon!, 40),
            ),
          badge(reaction),
        ],
      ),
    ),
  );
}
