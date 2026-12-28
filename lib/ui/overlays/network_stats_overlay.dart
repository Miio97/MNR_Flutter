import 'package:material_ui/material_ui.dart';

import '../../model/network_stats.dart';
import '../components/meeting_widgets.dart';
import '../components/network_indicator.dart';

class NetworkStatsOverlay extends StatelessWidget {
  const NetworkStatsOverlay(this.stats, {super.key});
  final NetworkStats? stats;

  @override
  Widget build(BuildContext context) {
    final link = stats;
    if (link == null || link.linkQuality == LinkQuality.unknown) {
      return label(
        'Chưa có số liệu. Đang chờ tín hiệu âm thanh hoặc video.',
        color: muted,
      );
    }
    final quality = link.linkQuality;
    final metrics = [
      if (link.rttMs case final rtt?) ('Độ trễ', '${rtt.round()} ms'),
      if (link.jitterMs case final jitter?)
        ('Dao động', '${jitter.toStringAsFixed(1)} ms'),
      if (link.lossPct case final loss?)
        ('Mất gói', '${loss.toStringAsFixed(1)}%'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: box(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              NetworkBars(quality),
              Expanded(
                child: label(
                  'Kết nối ${quality.title.toLowerCase()}',
                  color: quality.color,
                  bold: true,
                ),
              ),
            ],
          ),
          for (final (name, value) in metrics)
            Row(
              spacing: 8,
              children: [
                Expanded(child: label(name, color: muted)),
                Expanded(child: label(value, bold: true, align: TextAlign.end)),
              ],
            ),
        ],
      ),
    );
  }
}
