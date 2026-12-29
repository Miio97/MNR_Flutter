import 'package:material_ui/material_ui.dart';

import '../../controller/mock_meeting_controller.dart';
import '../../model/recording_layout.dart';
import 'video_tile.dart';

const presentationKey = ValueKey('meeting-presentation');

/// Read actual laid-out tiles, including overlapping, pinned and scrolled views.
/// Never read pixels from the activity, private drawers or system UI.
RecordingLayout? measureStage(
  GlobalKey key, {
  required String? selfId,
  required bool mirror,
  required String? presenter,
}) {
  final context = key.currentContext;
  final stage = context?.findRenderObject();
  if (context == null ||
      stage is! RenderBox ||
      !stage.attached ||
      !stage.hasSize ||
      stage.size.isEmpty) {
    return null;
  }
  final visible = Offset.zero & stage.size;
  final tiles = <RecordingTile>[];
  void collect(Element element) {
    final widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    final screen = widget.key == presentationKey;
    if (!screen && widget is! VideoTile) {
      element.visitChildElements(collect);
      return;
    }
    final box = element.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
    if (!rect.isFinite || rect.isEmpty || !visible.overlaps(rect)) return;
    if (widget is VideoTile) {
      final person = widget.person;
      final name = person.displayName;
      tiles.add(
        RecordingTile(
          person: person.participantId,
          bounds: rect,
          radius: widget.radius,
          label: widget.caption ?? shortName(name),
          initial: name.characters.firstOrNull ?? '?',
          active: widget.active,
          muted: !person.mediaState.micRequested,
          mirror: person.participantId == selfId && mirror,
          small: widget.small,
        ),
      );
    } else if (presenter != null) {
      tiles.add(
        RecordingTile(
          person: presenter,
          bounds: rect,
          radius: 22,
          label: '',
          initial: '',
          screen: true,
        ),
      );
    }
  }

  context.visitChildElements(collect);
  return tiles.isEmpty ? null : RecordingLayout(stage.size, tiles);
}
