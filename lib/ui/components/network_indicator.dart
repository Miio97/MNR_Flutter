import 'package:material_ui/material_ui.dart';

import '../../model/network_stats.dart';
import 'meeting_widgets.dart';

extension LinkAppearance on LinkQuality {
  String get title => switch (this) {
    LinkQuality.unknown => 'Chưa có số đo',
    LinkQuality.good => 'Tốt',
    LinkQuality.fair => 'Trung bình',
    LinkQuality.weak => 'Yếu',
  };

  Color get color => switch (this) {
    LinkQuality.unknown => muted,
    LinkQuality.good => mint,
    LinkQuality.fair => gold,
    LinkQuality.weak => pink,
  };
}

class NetworkIndicator extends StatelessWidget {
  const NetworkIndicator({super.key, required this.stats, required this.onTap});
  final NetworkStats? stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quality = stats?.linkQuality ?? LinkQuality.unknown;
    return Tooltip(
      message: 'Chất lượng mạng',
      child: Semantics(
        button: true,
        value: quality.title,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox.square(
            dimension: minTouchTarget,
            child: Center(
              child: Container(
                width: 36,
                height: 32,
                decoration: box(surface, 10),
                alignment: Alignment.center,
                child: NetworkBars(quality),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NetworkBars extends StatelessWidget {
  const NetworkBars(this.quality, {super.key});
  final LinkQuality quality;

  @override
  Widget build(BuildContext context) {
    final count = switch (quality) {
      LinkQuality.good => 3,
      LinkQuality.fair => 2,
      LinkQuality.weak => 1,
      LinkQuality.unknown => 0,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 2,
      children: [
        for (int i = 0; i < 3; i++)
          Container(
            width: 3,
            height: 6 + i * 4.0,
            decoration: BoxDecoration(
              color: i < count ? quality.color : line,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
      ],
    );
  }
}
