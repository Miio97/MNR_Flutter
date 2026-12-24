import 'package:material_ui/material_ui.dart';

import 'meeting_widgets.dart';
import '../../model/participant.dart';

Widget personRow(
  Participant p,
  int? photo,
  String desc,
  VoidCallback? onTap,
  Widget trailing,
) => row(
  p.displayName,
  desc,
  leading: avatar(photo, p.displayName),
  end: trailing,
  tap: onTap,
);
