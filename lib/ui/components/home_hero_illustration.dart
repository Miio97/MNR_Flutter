import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Minh họa vector cuộc họp trực tuyến ở đầu Trang chủ (không dùng ảnh raster).
class HomeHeroIllustration extends StatelessWidget {
  final double height;

  const HomeHeroIllustration({super.key, this.height = 176});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = AppColors.of(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF142E24), Color(0xFF1B3F31)]
                : const [Color(0xFFF0FAF4), Color(0xFFDCF2E6)],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MeetingHeroScenePainter(
                  isDark: isDark,
                  primary: tokens.primary,
                ),
              ),
            ),
            // Thẻ video call nổi 1
            Positioned(
              right: 84,
              top: 52,
              child: _MiniVideoCallCard(
                initials: 'TA',
                accent: const Color(0xFF0E7C57),
                shirtColor: const Color(0xFF1F7A59),
                isDark: isDark,
              ),
            ),
            // Thẻ video call nổi 2
            Positioned(
              right: 16,
              top: 32,
              child: _MiniVideoCallCard(
                initials: 'LH',
                accent: const Color(0xFF4CA97D),
                shirtColor: const Color(0xFF8CC46D),
                isDark: isDark,
                compact: true,
              ),
            ),
            // Biểu tượng cuộc gọi video đang phát
            Positioned(
              left: 88,
              top: 34,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1F4C3B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x160E3B2C),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.videocam_rounded,
                  size: 16,
                  color: tokens.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniVideoCallCard extends StatelessWidget {
  final String initials;
  final Color accent;
  final Color shirtColor;
  final bool isDark;
  final bool compact;

  const _MiniVideoCallCard({
    required this.initials,
    required this.accent,
    required this.shirtColor,
    required this.isDark,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final width = compact ? 60.0 : 68.0;
    final height = compact ? 58.0 : 66.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF17352A) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF2B5B49) : const Color(0xFFD0E9DC),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140E3B2C),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 6, 3),
            child: Row(
              children: [
                _dot(const Color(0xFF5CC195)),
                const SizedBox(width: 3),
                _dot(const Color(0xFFB5E3CE)),
                const SizedBox(width: 3),
                _dot(const Color(0xFFD7EFE3)),
              ],
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(5, 0, 5, 5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF204839)
                    : const Color(0xFFEDF8F2),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Container(
                width: compact ? 28 : 32,
                height: compact ? 28 : 32,
                decoration: BoxDecoration(
                  color: shirtColor.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color color) {
    return Container(
      width: 4,
      height: 4,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _MeetingHeroScenePainter extends CustomPainter {
  final bool isDark;
  final Color primary;

  const _MeetingHeroScenePainter({required this.isDark, required this.primary});

  @override
  void paint(Canvas canvas, Size size) {
    final skylinePaint = Paint()
      ..color = isDark ? const Color(0xFF1E4436) : const Color(0xFFD5EDE0);

    // Các khối tòa nhà nền nhẹ phía sau
    final buildings = <Rect>[
      Rect.fromLTWH(20, size.height * 0.26, 26, size.height * 0.56),
      Rect.fromLTWH(52, size.height * 0.18, 22, size.height * 0.64),
      Rect.fromLTWH(
        size.width * 0.50,
        size.height * 0.28,
        24,
        size.height * 0.52,
      ),
      Rect.fromLTWH(
        size.width * 0.86,
        size.height * 0.34,
        22,
        size.height * 0.46,
      ),
    ];
    for (final rect in buildings) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        skylinePaint,
      );
    }

    // Đồi cây xanh phía dưới
    final hillLight = Paint()
      ..color = isDark ? const Color(0xFF1D4E3B) : const Color(0xFFB5E3CC);
    final hillDark = Paint()
      ..color = isDark ? const Color(0xFF143A2C) : const Color(0xFF3E8E6E);

    final leftHill = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.22,
        size.height * 0.58,
        size.width * 0.48,
        size.height * 0.82,
      )
      ..lineTo(size.width * 0.48, size.height)
      ..close();
    canvas.drawPath(leftHill, hillLight);

    final rightHill = Path()
      ..moveTo(size.width * 0.58, size.height)
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.58,
        size.width,
        size.height * 0.72,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(rightHill, hillDark);

    // Đường cong kết nối tín hiệu giữa nhóm ngồi bàn và màn hình video
    final arcPaint = Paint()
      ..color = primary.withValues(alpha: isDark ? 0.45 : 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final wavePath = Path()
      ..moveTo(114, 52)
      ..cubicTo(155, 22, 185, 95, 220, 68);
    _drawDashedPath(canvas, wavePath, arcPaint, dash: 5, gap: 4);

    // Hai thành viên tối giản ngồi tại bàn họp (bên trái)
    _drawPerson(
      canvas,
      center: Offset(64, size.height * 0.56),
      shirt: isDark ? const Color(0xFF3DA67E) : const Color(0xFF56B892),
      hair: const Color(0xFF17362B),
      skin: const Color(0xFFF3C6A5),
    );
    _drawPerson(
      canvas,
      center: Offset(118, size.height * 0.50),
      shirt: isDark ? const Color(0xFFD3B489) : const Color(0xFFEBD2AE),
      hair: const Color(0xFF3A291F),
      skin: const Color(0xFFF1C09C),
    );

    // Mặt bàn họp + laptop
    final deskPaint = Paint()
      ..color = isDark ? const Color(0xFF285F4B) : const Color(0xFF83C7A9);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(28, size.height * 0.72, 134, 14),
        const Radius.circular(7),
      ),
      deskPaint,
    );

    final laptopPaint = Paint()
      ..color = isDark ? const Color(0xFFAEDAC6) : const Color(0xFF47695C);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(76, size.height * 0.62, 26, 16),
        const Radius.circular(3),
      ),
      laptopPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(122, size.height * 0.63, 22, 15),
        const Radius.circular(3),
      ),
      laptopPaint,
    );

    // Cây xanh trang trí bên phải
    final treePaint = Paint()
      ..color = isDark ? const Color(0xFF2B6F56) : const Color(0xFF54A885);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width - 22, size.height * 0.64),
        width: 16,
        height: 30,
      ),
      treePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(14, size.height * 0.62),
        width: 14,
        height: 26,
      ),
      treePaint,
    );
  }

  void _drawPerson(
    Canvas canvas, {
    required Offset center,
    required Color shirt,
    required Color hair,
    required Color skin,
  }) {
    // Thân áo
    final body = Path()
      ..moveTo(center.dx - 20, center.dy + 34)
      ..quadraticBezierTo(
        center.dx - 18,
        center.dy + 8,
        center.dx,
        center.dy + 8,
      )
      ..quadraticBezierTo(
        center.dx + 18,
        center.dy + 8,
        center.dx + 20,
        center.dy + 34,
      )
      ..close();
    canvas.drawPath(body, Paint()..color = shirt);

    // Tóc & đầu
    canvas.drawCircle(
      Offset(center.dx, center.dy - 6),
      11.5,
      Paint()..color = hair,
    );
    canvas.drawCircle(
      Offset(center.dx, center.dy - 3),
      9.2,
      Paint()..color = skin,
    );
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MeetingHeroScenePainter oldDelegate) {
    return oldDelegate.isDark != isDark || oldDelegate.primary != primary;
  }
}
