import 'package:material_ui/material_ui.dart';

/// Meeting icons only, from the checked local Figma preview.
class MeetingIcon extends StatelessWidget {
  const MeetingIcon(this.keyId, {required this.color, super.key});
  final Color color;
  final String keyId;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _FigmaVectorPainter(keyId, color));
}

class _FigmaVectorPainter extends CustomPainter {
  const _FigmaVectorPainter(this.keyId, this.color);
  final Color color;
  final String keyId;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    switch (keyId) {
      case '10fffc05':
        canvas.scale(size.width / 30, size.height / 30);
        canvas.save();
        canvas.translate(3.75, 3.75);
        {
          final path = Path();
          path.moveTo(11.25, 7.5);
          path.cubicTo(10.255, 7.5, 9.302, 7.895, 8.598, 8.598);
          path.cubicTo(7.895, 9.302, 7.5, 10.255, 7.5, 11.25);
          path.cubicTo(7.5, 12.245, 7.895, 13.198, 8.598, 13.902);
          path.cubicTo(9.302, 14.605, 10.255, 15, 11.25, 15);
          path.cubicTo(12.245, 15, 13.198, 14.605, 13.902, 13.902);
          path.cubicTo(14.605, 13.198, 15, 12.245, 15, 11.25);
          path.cubicTo(15, 10.255, 14.605, 9.302, 13.902, 8.598);
          path.cubicTo(13.198, 7.895, 12.245, 7.5, 11.25, 7.5);
          path.close();
          path.moveTo(11.25, 0);
          path.cubicTo(9.773, 0, 8.31, 0.291, 6.945, 0.856);
          path.cubicTo(5.58, 1.422, 4.34, 2.25, 3.295, 3.295);
          path.cubicTo(2.25, 4.34, 1.422, 5.58, 0.856, 6.945);
          path.cubicTo(0.291, 8.31, 0, 9.773, 0, 11.25);
          path.cubicTo(0, 12.727, 0.291, 14.19, 0.856, 15.555);
          path.cubicTo(1.422, 16.92, 2.25, 18.16, 3.295, 19.205);
          path.cubicTo(4.34, 20.25, 5.58, 21.078, 6.945, 21.644);
          path.cubicTo(8.31, 22.209, 9.773, 22.5, 11.25, 22.5);
          path.cubicTo(14.234, 22.5, 17.095, 21.315, 19.205, 19.205);
          path.cubicTo(21.315, 17.095, 22.5, 14.234, 22.5, 11.25);
          path.cubicTo(22.5, 8.266, 21.315, 5.405, 19.205, 3.295);
          path.cubicTo(17.095, 1.185, 14.234, 0, 11.25, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.063
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '11d31763':
        canvas.scale(size.width / 19, size.height / 19);
        canvas.save();
        canvas.translate(3.167, 8.708);
        {
          final path = Path();
          path.moveTo(1.583, 0.792);
          path.cubicTo(1.583, 1.229, 1.229, 1.583, 0.792, 1.583);
          path.cubicTo(0.354, 1.583, 0, 1.229, 0, 0.792);
          path.cubicTo(0, 0.354, 0.354, 0, 0.792, 0);
          path.cubicTo(1.229, 0, 1.583, 0.354, 1.583, 0.792);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(8.708, 8.708);
        {
          final path = Path();
          path.moveTo(1.583, 0.792);
          path.cubicTo(1.583, 1.229, 1.229, 1.583, 0.792, 1.583);
          path.cubicTo(0.354, 1.583, 0, 1.229, 0, 0.792);
          path.cubicTo(0, 0.354, 0.354, 0, 0.792, 0);
          path.cubicTo(1.229, 0, 1.583, 0.354, 1.583, 0.792);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(14.25, 8.708);
        {
          final path = Path();
          path.moveTo(1.583, 0.792);
          path.cubicTo(1.583, 1.229, 1.229, 1.583, 0.792, 1.583);
          path.cubicTo(0.354, 1.583, 0, 1.229, 0, 0.792);
          path.cubicTo(0, 0.354, 0.354, 0, 0.792, 0);
          path.cubicTo(1.229, 0, 1.583, 0.354, 1.583, 0.792);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '1322d71e':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(1.95, 4.283);
        {
          final path = Path();
          path.moveTo(3.3, 9.217);
          path.lineTo(11.55, 9.217);
          path.cubicTo(12.346, 9.236, 13.117, 8.939, 13.693, 8.391);
          path.cubicTo(14.27, 7.842, 14.605, 7.087, 14.625, 6.292);
          path.cubicTo(14.645, 5.496, 14.348, 4.725, 13.799, 4.148);
          path.cubicTo(13.251, 3.572, 12.496, 3.236, 11.7, 3.217);
          path.cubicTo(11.439, 2.34, 10.917, 1.563, 10.204, 0.991);
          path.cubicTo(9.491, 0.418, 8.62, 0.077, 7.708, 0.011);
          path.cubicTo(6.795, -0.054, 5.885, 0.161, 5.097, 0.626);
          path.cubicTo(4.31, 1.092, 3.683, 1.786, 3.3, 2.617);
          path.cubicTo(2.425, 2.617, 1.585, 2.964, 0.967, 3.583);
          path.cubicTo(0.348, 4.202, 0, 5.041, 0, 5.917);
          path.cubicTo(0, 6.792, 0.348, 7.631, 0.967, 8.25);
          path.cubicTo(1.585, 8.869, 2.425, 9.217, 3.3, 9.217);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '15511cdd':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(0.833, 10.833);
          path.lineTo(5, 6.667);
          path.lineTo(8.333, 10);
          path.lineTo(10.833, 7.5);
          path.lineTo(14.167, 10.833);
          path.moveTo(10.833, 4.167);
          path.lineTo(10.842, 4.167);
          path.moveTo(1.667, 0);
          path.lineTo(13.333, 0);
          path.cubicTo(13.775, 0, 14.199, 0.176, 14.512, 0.488);
          path.cubicTo(14.824, 0.801, 15, 1.225, 15, 1.667);
          path.lineTo(15, 11.667);
          path.cubicTo(15, 12.109, 14.824, 12.533, 14.512, 12.845);
          path.cubicTo(14.199, 13.158, 13.775, 13.333, 13.333, 13.333);
          path.lineTo(1.667, 13.333);
          path.cubicTo(1.225, 13.333, 0.801, 13.158, 0.488, 12.845);
          path.cubicTo(0.176, 12.533, 0, 12.109, 0, 11.667);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '16e18d1c':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(2.125, 2.125);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(4.958, 0);
          path.lineTo(4.958, 4.958);
          path.lineTo(0, 4.958);
          path.lineTo(0, 0);
          path.close();
          path.moveTo(7.792, 0);
          path.lineTo(12.75, 0);
          path.lineTo(12.75, 4.958);
          path.lineTo(7.792, 4.958);
          path.lineTo(7.792, 0);
          path.close();
          path.moveTo(0, 7.792);
          path.lineTo(4.958, 7.792);
          path.lineTo(4.958, 12.75);
          path.lineTo(0, 12.75);
          path.lineTo(0, 7.792);
          path.close();
          path.moveTo(7.792, 7.792);
          path.lineTo(12.75, 7.792);
          path.lineTo(12.75, 12.75);
          path.lineTo(7.792, 12.75);
          path.lineTo(7.792, 7.792);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.275
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '174f77f6':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(6.375, 4.25);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(4.25, 4.25);
          path.lineTo(0, 8.5);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.169
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '187e51a6':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(1.667, 3.333);
        {
          final path = Path();
          path.moveTo(10.833, 13.333);
          path.lineTo(10.833, 11.667);
          path.cubicTo(10.833, 10.783, 10.482, 9.935, 9.857, 9.31);
          path.cubicTo(9.232, 8.685, 8.384, 8.333, 7.5, 8.333);
          path.lineTo(3.333, 8.333);
          path.cubicTo(2.449, 8.333, 1.601, 8.685, 0.976, 9.31);
          path.cubicTo(0.351, 9.935, 0, 10.783, 0, 11.667);
          path.lineTo(0, 13.333);
          path.moveTo(16.667, 13.333);
          path.lineTo(16.667, 11.667);
          path.cubicTo(16.672, 10.924, 16.428, 10.201, 15.975, 9.612);
          path.cubicTo(15.523, 9.023, 14.886, 8.602, 14.167, 8.417);
          path.moveTo(10.833, 0.167);
          path.cubicTo(11.5, 0.386, 12.081, 0.81, 12.493, 1.379);
          path.cubicTo(12.904, 1.947, 13.126, 2.631, 13.126, 3.333);
          path.cubicTo(13.126, 4.035, 12.904, 4.719, 12.493, 5.288);
          path.cubicTo(12.081, 5.857, 11.5, 6.281, 10.833, 6.5);
          path.moveTo(8.333, 3.333);
          path.cubicTo(8.333, 4.217, 7.982, 5.065, 7.357, 5.69);
          path.cubicTo(6.732, 6.315, 5.884, 6.667, 5, 6.667);
          path.cubicTo(4.116, 6.667, 3.268, 6.315, 2.643, 5.69);
          path.cubicTo(2.018, 5.065, 1.667, 4.217, 1.667, 3.333);
          path.cubicTo(1.667, 2.449, 2.018, 1.601, 2.643, 0.976);
          path.cubicTo(3.268, 0.351, 4.116, 0, 5, 0);
          path.cubicTo(5.884, 0, 6.732, 0.351, 7.357, 0.976);
          path.cubicTo(7.982, 1.601, 8.333, 2.449, 8.333, 3.333);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '18950396':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 4.167);
        {
          final path = Path();
          path.moveTo(0.833, 1.667);
          path.lineTo(7.5, 6.667);
          path.lineTo(14.167, 1.667);
          path.moveTo(0.833, 0);
          path.lineTo(14.167, 0);
          path.cubicTo(14.388, 0, 14.6, 0.088, 14.756, 0.244);
          path.cubicTo(14.912, 0.4, 15, 0.612, 15, 0.833);
          path.lineTo(15, 10.833);
          path.lineTo(0, 10.833);
          path.lineTo(0, 0.833);
          path.cubicTo(0, 0.612, 0.088, 0.4, 0.244, 0.244);
          path.cubicTo(0.4, 0.088, 0.612, 0, 0.833, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '1984709a':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(11.667, 13.333);
          path.lineTo(11.667, 10.833);
          path.cubicTo(11.667, 10.391, 11.842, 9.967, 12.155, 9.655);
          path.cubicTo(12.467, 9.342, 12.891, 9.167, 13.333, 9.167);
          path.lineTo(14.167, 9.167);
          path.moveTo(5, 5.833);
          path.lineTo(5.008, 5.833);
          path.moveTo(10, 5.833);
          path.lineTo(10.008, 5.833);
          path.moveTo(5, 9.167);
          path.cubicTo(6.25, 10.667, 8.75, 10.667, 10, 9.167);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 9.75, 13.917, 10.833, 12.5, 12.083);
          path.cubicTo(11.5, 13, 10, 15, 7.5, 15);
          path.cubicTo(6.017, 15, 4.567, 14.56, 3.333, 13.736);
          path.cubicTo(2.1, 12.912, 1.139, 11.741, 0.571, 10.37);
          path.cubicTo(0.003, 9, -0.145, 7.492, 0.144, 6.037);
          path.cubicTo(0.434, 4.582, 1.148, 3.246, 2.197, 2.197);
          path.cubicTo(3.246, 1.148, 4.582, 0.434, 6.037, 0.144);
          path.cubicTo(7.492, -0.145, 9, 0.003, 10.37, 0.571);
          path.cubicTo(11.741, 1.139, 12.912, 2.1, 13.736, 3.333);
          path.cubicTo(14.56, 4.567, 15, 6.017, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '1f3f8452':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(2.25, 3);
        {
          final path = Path();
          path.moveTo(0, 1.5);
          path.lineTo(3.75, 4.5);
          path.lineTo(6.75, 0);
          path.lineTo(9.75, 4.5);
          path.lineTo(13.5, 1.5);
          path.lineTo(12, 10.5);
          path.lineTo(1.5, 10.5);
          path.lineTo(0, 1.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '21454b7a':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 2.306);
        {
          final path = Path();
          path.moveTo(0, 0.694);
          path.lineTo(12, 12.694);
          path.moveTo(8.25, 5.944);
          path.lineTo(8.25, 2.194);
          path.cubicTo(8.237, 1.673, 8.044, 1.173, 7.703, 0.779);
          path.cubicTo(7.363, 0.385, 6.896, 0.121, 6.383, 0.033);
          path.cubicTo(5.87, -0.056, 5.342, 0.037, 4.889, 0.294);
          path.cubicTo(4.436, 0.551, 4.087, 0.958, 3.9, 1.444);
          path.moveTo(7.95, 8.194);
          path.cubicTo(7.7, 8.678, 7.283, 9.055, 6.776, 9.255);
          path.cubicTo(6.269, 9.455, 5.707, 9.464, 5.194, 9.28);
          path.cubicTo(4.681, 9.097, 4.252, 8.734, 3.986, 8.258);
          path.cubicTo(3.721, 7.783, 3.637, 7.227, 3.75, 6.694);
          path.lineTo(3.75, 5.194);
          path.moveTo(1.5, 5.944);
          path.lineTo(1.5, 6.694);
          path.cubicTo(1.496, 7.565, 1.744, 8.417, 2.215, 9.15);
          path.cubicTo(2.686, 9.882, 3.36, 10.461, 4.153, 10.819);
          path.cubicTo(4.947, 11.176, 5.827, 11.295, 6.688, 11.162);
          path.cubicTo(7.548, 11.029, 8.351, 10.649, 9, 10.069);
          path.moveTo(10.5, 6.694);
          path.lineTo(10.5, 5.944);
          path.moveTo(6, 11.194);
          path.lineTo(6, 13.444);
          path.moveTo(3.75, 13.444);
          path.lineTo(8.25, 13.444);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '2a8cb3b9':
        canvas.scale(size.width / 12, size.height / 12);
        canvas.save();
        canvas.translate(4.5, 1);
        {
          final path = Path();
          path.moveTo(1.5, 0);
          path.cubicTo(2.328, 0, 3, 0.672, 3, 1.5);
          path.lineTo(3, 4.5);
          path.cubicTo(3, 5.328, 2.328, 6, 1.5, 6);
          path.cubicTo(0.672, 6, 0, 5.328, 0, 4.5);
          path.lineTo(0, 1.5);
          path.cubicTo(0, 0.672, 0.672, 0, 1.5, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(2.5, 5);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(0, 1);
          path.cubicTo(0, 1.928, 0.369, 2.818, 1.025, 3.475);
          path.cubicTo(1.682, 4.131, 2.572, 4.5, 3.5, 4.5);
          path.moveTo(3.5, 4.5);
          path.cubicTo(4.428, 4.5, 5.318, 4.131, 5.975, 3.475);
          path.cubicTo(6.631, 2.818, 7, 1.928, 7, 1);
          path.lineTo(7, 0);
          path.moveTo(3.5, 4.5);
          path.lineTo(3.5, 6);
          path.moveTo(2, 6);
          path.lineTo(5, 6);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '2c8e7239':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(11.667, 13.333);
          path.lineTo(11.667, 10.833);
          path.cubicTo(11.667, 10.391, 11.842, 9.967, 12.155, 9.655);
          path.cubicTo(12.467, 9.342, 12.891, 9.167, 13.333, 9.167);
          path.lineTo(14.167, 9.167);
          path.moveTo(5, 5.833);
          path.lineTo(5.008, 5.833);
          path.moveTo(10, 5.833);
          path.lineTo(10.008, 5.833);
          path.moveTo(5, 9.167);
          path.cubicTo(6.25, 10.667, 8.75, 10.667, 10, 9.167);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 9.75, 13.917, 10.833, 12.5, 12.083);
          path.cubicTo(11.5, 13, 10, 15, 7.5, 15);
          path.cubicTo(6.017, 15, 4.567, 14.56, 3.333, 13.736);
          path.cubicTo(2.1, 12.912, 1.139, 11.741, 0.571, 10.37);
          path.cubicTo(0.003, 9, -0.145, 7.492, 0.144, 6.037);
          path.cubicTo(0.434, 4.582, 1.148, 3.246, 2.197, 2.197);
          path.cubicTo(3.246, 1.148, 4.582, 0.434, 6.037, 0.144);
          path.cubicTo(7.492, -0.145, 9, 0.003, 10.37, 0.571);
          path.cubicTo(11.741, 1.139, 12.912, 2.1, 13.736, 3.333);
          path.cubicTo(14.56, 4.567, 15, 6.017, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '2dccef9f':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(2.25, 3.75);
        {
          final path = Path();
          path.moveTo(0.75, 1.5);
          path.lineTo(6.75, 6);
          path.lineTo(12.75, 1.5);
          path.moveTo(0.75, 0);
          path.lineTo(12.75, 0);
          path.cubicTo(12.949, 0, 13.14, 0.079, 13.28, 0.22);
          path.cubicTo(13.421, 0.36, 13.5, 0.551, 13.5, 0.75);
          path.lineTo(13.5, 9.75);
          path.lineTo(0, 9.75);
          path.lineTo(0, 0.75);
          path.cubicTo(0, 0.551, 0.079, 0.36, 0.22, 0.22);
          path.cubicTo(0.36, 0.079, 0.551, 0, 0.75, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '2e1030d1':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(5.833, 0);
          path.lineTo(9.167, 0);
          path.lineTo(9.583, 2.083);
          path.lineTo(11.25, 3.083);
          path.lineTo(13.25, 2.417);
          path.lineTo(14.917, 5.333);
          path.lineTo(13.333, 6.75);
          path.lineTo(13.333, 8.667);
          path.lineTo(14.833, 10.167);
          path.lineTo(13.167, 13);
          path.lineTo(11.167, 12.333);
          path.lineTo(9.5, 13.333);
          path.lineTo(9.167, 15.333);
          path.lineTo(5.833, 15.333);
          path.lineTo(5.5, 13.333);
          path.lineTo(3.75, 12.333);
          path.lineTo(1.75, 13);
          path.lineTo(0.083, 10.167);
          path.lineTo(1.667, 8.667);
          path.lineTo(1.667, 6.667);
          path.lineTo(0, 5.333);
          path.lineTo(1.667, 2.417);
          path.lineTo(3.667, 3.083);
          path.lineTo(5.417, 2.083);
          path.lineTo(5.833, 0);
          path.close();
          path.moveTo(10, 7.5);
          path.cubicTo(10, 8.163, 9.737, 8.799, 9.268, 9.268);
          path.cubicTo(8.799, 9.737, 8.163, 10, 7.5, 10);
          path.cubicTo(6.837, 10, 6.201, 9.737, 5.732, 9.268);
          path.cubicTo(5.263, 8.799, 5, 8.163, 5, 7.5);
          path.cubicTo(5, 6.837, 5.263, 6.201, 5.732, 5.732);
          path.cubicTo(6.201, 5.263, 6.837, 5, 7.5, 5);
          path.cubicTo(8.163, 5, 8.799, 5.263, 9.268, 5.732);
          path.cubicTo(9.737, 6.201, 10, 6.837, 10, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '2f2ddc09':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3.75, 3.75);
        {
          final path = Path();
          path.moveTo(5.25, 0);
          path.lineTo(5.25, 10.5);
          path.moveTo(0, 5.25);
          path.lineTo(10.5, 5.25);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '30417d3d':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.5);
        {
          final path = Path();
          path.moveTo(4.167, 15);
          path.lineTo(0, 15);
          path.lineTo(0, 0);
          path.lineTo(10, 0);
          path.lineTo(10, 4.167);
          path.moveTo(10, 10.833);
          path.lineTo(10, 15);
          path.lineTo(7.5, 15);
          path.moveTo(5, 7.5);
          path.lineTo(15, 7.5);
          path.moveTo(15, 7.5);
          path.lineTo(11.667, 4.167);
          path.moveTo(15, 7.5);
          path.lineTo(11.667, 10.833);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '306ae245':
        canvas.scale(size.width / 13, size.height / 13);
        canvas.save();
        canvas.translate(2.167, 2.167);
        {
          final path = Path();
          path.moveTo(0, 8.667);
          path.lineTo(0, 6.5);
          path.moveTo(2.708, 8.667);
          path.lineTo(2.708, 4.875);
          path.moveTo(5.417, 8.667);
          path.lineTo(5.417, 2.708);
          path.moveTo(8.125, 8.667);
          path.lineTo(8.125, 0);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '3694087':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(7.5, 6.667);
          path.lineTo(7.5, 10.833);
          path.moveTo(7.5, 4.167);
          path.lineTo(7.508, 4.167);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '39adde37':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(3.333, 5.833);
          path.lineTo(3.333, 14.167);
          path.moveTo(3.333, 5.833);
          path.lineTo(0, 5.833);
          path.lineTo(0, 14.167);
          path.lineTo(3.333, 14.167);
          path.moveTo(3.333, 5.833);
          path.lineTo(7.917, 0);
          path.cubicTo(8.428, 0.18, 8.867, 0.521, 9.167, 0.972);
          path.cubicTo(9.468, 1.423, 9.614, 1.959, 9.583, 2.5);
          path.lineTo(9.167, 5);
          path.lineTo(13.333, 5);
          path.cubicTo(13.592, 4.992, 13.849, 5.044, 14.084, 5.152);
          path.cubicTo(14.32, 5.261, 14.526, 5.422, 14.688, 5.625);
          path.cubicTo(14.85, 5.827, 14.962, 6.064, 15.016, 6.317);
          path.cubicTo(15.07, 6.57, 15.065, 6.833, 15, 7.083);
          path.lineTo(13.333, 12.917);
          path.cubicTo(13.239, 13.283, 13.022, 13.607, 12.719, 13.834);
          path.cubicTo(12.416, 14.061, 12.045, 14.179, 11.667, 14.167);
          path.lineTo(3.333, 14.167);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '39c0aa80':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.112, 1.25);
        {
          final path = Path();
          path.moveTo(3.555, 7.917);
          path.lineTo(3.555, 2.917);
          path.cubicTo(3.555, 2.585, 3.686, 2.267, 3.921, 2.033);
          path.cubicTo(4.155, 1.798, 4.473, 1.667, 4.805, 1.667);
          path.cubicTo(5.136, 1.667, 5.454, 1.798, 5.688, 2.033);
          path.cubicTo(5.923, 2.267, 6.055, 2.585, 6.055, 2.917);
          path.lineTo(6.055, 7.083);
          path.lineTo(6.055, 1.25);
          path.cubicTo(6.055, 0.918, 6.186, 0.601, 6.421, 0.366);
          path.cubicTo(6.655, 0.132, 6.973, 0, 7.305, 0);
          path.cubicTo(7.636, 0, 7.954, 0.132, 8.188, 0.366);
          path.cubicTo(8.423, 0.601, 8.555, 0.918, 8.555, 1.25);
          path.lineTo(8.555, 7.083);
          path.lineTo(8.555, 2.083);
          path.cubicTo(8.555, 1.752, 8.686, 1.434, 8.921, 1.199);
          path.cubicTo(9.155, 0.965, 9.473, 0.833, 9.805, 0.833);
          path.cubicTo(10.136, 0.833, 10.454, 0.965, 10.688, 1.199);
          path.cubicTo(10.923, 1.434, 11.055, 1.752, 11.055, 2.083);
          path.lineTo(11.055, 8.75);
          path.lineTo(11.055, 5.417);
          path.cubicTo(11.055, 5.085, 11.186, 4.767, 11.421, 4.533);
          path.cubicTo(11.655, 4.298, 11.973, 4.167, 12.305, 4.167);
          path.cubicTo(12.636, 4.167, 12.954, 4.298, 13.188, 4.533);
          path.cubicTo(13.423, 4.767, 13.555, 5.085, 13.555, 5.417);
          path.lineTo(13.555, 11.25);
          path.cubicTo(13.555, 12.576, 13.028, 13.848, 12.09, 14.786);
          path.cubicTo(11.152, 15.723, 9.881, 16.25, 8.555, 16.25);
          path.lineTo(7.721, 16.25);
          path.cubicTo(6.91, 16.267, 6.106, 16.086, 5.38, 15.723);
          path.cubicTo(4.654, 15.36, 4.028, 14.826, 3.555, 14.167);
          path.lineTo(0.221, 9.583);
          path.cubicTo(0.049, 9.334, -0.026, 9.031, 0.008, 8.731);
          path.cubicTo(0.043, 8.43, 0.185, 8.152, 0.409, 7.948);
          path.cubicTo(0.633, 7.745, 0.923, 7.629, 1.226, 7.624);
          path.cubicTo(1.528, 7.618, 1.823, 7.722, 2.055, 7.917);
          path.lineTo(3.555, 9.583);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '3b389fbb':
        canvas.scale(size.width / 19, size.height / 19);
        canvas.save();
        canvas.translate(4.75, 3.958);
        {
          final path = Path();
          path.moveTo(4.75, 2.375);
          path.cubicTo(4.75, 3.687, 3.687, 4.75, 2.375, 4.75);
          path.cubicTo(1.063, 4.75, 0, 3.687, 0, 2.375);
          path.cubicTo(0, 1.063, 1.063, 0, 2.375, 0);
          path.cubicTo(3.687, 0, 4.75, 1.063, 4.75, 2.375);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(1.583, 3.958);
        {
          final path = Path();
          path.moveTo(0, 11.875);
          path.lineTo(0, 10.292);
          path.cubicTo(0, 9.452, 0.334, 8.646, 0.927, 8.052);
          path.cubicTo(1.521, 7.459, 2.327, 7.125, 3.167, 7.125);
          path.lineTo(7.917, 7.125);
          path.cubicTo(8.757, 7.125, 9.562, 7.459, 10.156, 8.052);
          path.cubicTo(10.75, 8.646, 11.083, 9.452, 11.083, 10.292);
          path.lineTo(11.083, 11.875);
          path.moveTo(11.083, 0);
          path.cubicTo(11.713, 0, 12.317, 0.25, 12.763, 0.696);
          path.cubicTo(13.208, 1.141, 13.458, 1.745, 13.458, 2.375);
          path.cubicTo(13.458, 3.005, 13.208, 3.609, 12.763, 4.054);
          path.cubicTo(12.317, 4.5, 11.713, 4.75, 11.083, 4.75);
          path.moveTo(15.833, 11.875);
          path.lineTo(15.833, 10.292);
          path.cubicTo(15.856, 9.573, 15.633, 8.867, 15.202, 8.292);
          path.cubicTo(14.77, 7.716, 14.155, 7.305, 13.458, 7.125);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '42400fd7':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(3.542, 2.125);
        {
          final path = Path();
          path.moveTo(2.833, 3.542);
          path.lineTo(7.083, 3.542);
          path.moveTo(2.833, 6.375);
          path.lineTo(7.083, 6.375);
          path.moveTo(2.833, 9.208);
          path.lineTo(4.958, 9.208);
          path.moveTo(0, 0);
          path.lineTo(9.917, 0);
          path.lineTo(9.917, 12.75);
          path.lineTo(0, 12.75);
          path.lineTo(0, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.275
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '44172921':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 2.5);
        {
          final path = Path();
          path.moveTo(6.667, 2.5);
          path.lineTo(0, 2.5);
          path.lineTo(0, 14.167);
          path.lineTo(11.667, 14.167);
          path.lineTo(11.667, 7.5);
          path.moveTo(5, 9.167);
          path.lineTo(5.833, 5.833);
          path.lineTo(11.667, 0);
          path.lineTo(14.167, 2.5);
          path.lineTo(8.333, 8.333);
          path.lineTo(5, 9.167);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '46ad2b75':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(1.667, 2.5);
        {
          final path = Path();
          path.moveTo(16.667, 0);
          path.lineTo(5.833, 10);
          path.moveTo(16.667, 0);
          path.lineTo(10.833, 15.833);
          path.lineTo(6.667, 9.167);
          path.lineTo(0, 5.833);
          path.lineTo(16.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4899744':
        canvas.scale(size.width / 13, size.height / 13);
        canvas.save();
        canvas.translate(1.625, 2.708);
        {
          final path = Path();
          path.moveTo(0, 3.792);
          path.lineTo(0, 4.333);
          path.moveTo(2.167, 2.167);
          path.lineTo(2.167, 5.417);
          path.moveTo(4.875, 0);
          path.lineTo(4.875, 7.583);
          path.moveTo(7.583, 2.708);
          path.lineTo(7.583, 4.875);
          path.moveTo(9.75, 3.792);
          path.lineTo(9.75, 4.333);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4909fd2e':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(2.25, 3.75);
        {
          final path = Path();
          path.moveTo(0.75, 1.5);
          path.lineTo(6.75, 6);
          path.lineTo(12.75, 1.5);
          path.moveTo(0.75, 0);
          path.lineTo(12.75, 0);
          path.cubicTo(12.949, 0, 13.14, 0.079, 13.28, 0.22);
          path.cubicTo(13.421, 0.36, 13.5, 0.551, 13.5, 0.75);
          path.lineTo(13.5, 9.75);
          path.lineTo(0, 9.75);
          path.lineTo(0, 0.75);
          path.cubicTo(0, 0.551, 0.079, 0.36, 0.22, 0.22);
          path.cubicTo(0.36, 0.079, 0.551, 0, 0.75, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4ba2177a':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3.75, 3);
        {
          final path = Path();
          path.moveTo(3.75, 5.625);
          path.lineTo(3.758, 5.625);
          path.moveTo(6.383, 5.625);
          path.lineTo(6.39, 5.625);
          path.moveTo(9.015, 5.625);
          path.lineTo(9.023, 5.625);
          path.moveTo(12, 5.625);
          path.cubicTo(12, 7.117, 11.407, 8.548, 10.352, 9.602);
          path.cubicTo(9.298, 10.657, 7.867, 11.25, 6.375, 11.25);
          path.lineTo(0, 11.25);
          path.lineTo(1.125, 7.875);
          path.cubicTo(0.768, 7.095, 0.595, 6.243, 0.618, 5.386);
          path.cubicTo(0.641, 4.528, 0.86, 3.687, 1.258, 2.927);
          path.cubicTo(1.656, 2.167, 2.223, 1.508, 2.915, 1.001);
          path.cubicTo(3.607, 0.493, 4.405, 0.151, 5.25, 0);
          path.lineTo(6.375, 0);
          path.cubicTo(7.867, 0, 9.298, 0.593, 10.352, 1.648);
          path.cubicTo(11.407, 2.702, 12, 4.133, 12, 5.625);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.35
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4d7e8886':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(2.125, 2.125);
        {
          final path = Path();
          path.moveTo(3.542, 7.792);
          path.cubicTo(3.542, 8.543, 3.84, 9.264, 4.372, 9.795);
          path.cubicTo(4.903, 10.326, 5.624, 10.625, 6.375, 10.625);
          path.cubicTo(7.126, 10.625, 7.847, 10.326, 8.378, 9.795);
          path.cubicTo(8.91, 9.264, 9.208, 8.543, 9.208, 7.792);
          path.moveTo(4.25, 4.25);
          path.lineTo(4.257, 4.25);
          path.moveTo(8.5, 4.25);
          path.lineTo(8.507, 4.25);
          path.moveTo(12.75, 6.375);
          path.cubicTo(12.75, 7.212, 12.585, 8.041, 12.265, 8.815);
          path.cubicTo(11.944, 9.588, 11.475, 10.291, 10.883, 10.883);
          path.cubicTo(10.291, 11.475, 9.588, 11.944, 8.815, 12.265);
          path.cubicTo(8.041, 12.585, 7.212, 12.75, 6.375, 12.75);
          path.cubicTo(5.538, 12.75, 4.709, 12.585, 3.935, 12.265);
          path.cubicTo(3.162, 11.944, 2.459, 11.475, 1.867, 10.883);
          path.cubicTo(1.275, 10.291, 0.806, 9.588, 0.485, 8.815);
          path.cubicTo(0.165, 8.041, 0, 7.212, 0, 6.375);
          path.cubicTo(0, 5.538, 0.165, 4.709, 0.485, 3.935);
          path.cubicTo(0.806, 3.162, 1.275, 2.459, 1.867, 1.867);
          path.cubicTo(2.459, 1.275, 3.162, 0.806, 3.935, 0.485);
          path.cubicTo(4.709, 0.165, 5.538, 0, 6.375, 0);
          path.cubicTo(7.212, 0, 8.041, 0.165, 8.815, 0.485);
          path.cubicTo(9.588, 0.806, 10.291, 1.275, 10.883, 1.867);
          path.cubicTo(11.475, 2.459, 11.944, 3.162, 12.265, 3.935);
          path.cubicTo(12.585, 4.709, 12.75, 5.538, 12.75, 6.375);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.275
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4de1aa2d':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(7.5, 3.333);
          path.lineTo(7.5, 7.5);
          path.lineTo(10, 9.167);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4e89ea9a':
        canvas.scale(size.width / 19, size.height / 19);
        canvas.save();
        canvas.translate(1.583, 7.268);
        {
          final path = Path();
          path.moveTo(0, 3.024);
          path.cubicTo(2.178, 1.077, 4.996, 0, 7.917, 0);
          path.cubicTo(10.838, 0, 13.657, 1.077, 15.834, 3.024);
          path.lineTo(15.834, 6.191);
          path.cubicTo(15.839, 6.332, 15.806, 6.472, 15.738, 6.596);
          path.cubicTo(15.671, 6.72, 15.571, 6.824, 15.45, 6.897);
          path.cubicTo(15.329, 6.969, 15.19, 7.008, 15.049, 7.009);
          path.cubicTo(14.908, 7.011, 14.769, 6.974, 14.646, 6.903);
          path.lineTo(11.875, 5.399);
          path.lineTo(11.875, 3.024);
          path.cubicTo(10.672, 2.329, 9.307, 1.963, 7.917, 1.963);
          path.cubicTo(6.527, 1.963, 5.162, 2.329, 3.959, 3.024);
          path.lineTo(3.959, 5.399);
          path.lineTo(1.188, 6.903);
          path.cubicTo(1.066, 6.974, 0.927, 7.011, 0.785, 7.009);
          path.cubicTo(0.644, 7.008, 0.506, 6.969, 0.384, 6.897);
          path.cubicTo(0.263, 6.824, 0.164, 6.72, 0.096, 6.596);
          path.cubicTo(0.029, 6.472, -0.004, 6.332, 0, 6.191);
          path.lineTo(0, 3.024);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '4ff40aa8':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.167, 4.76);
        {
          final path = Path();
          path.moveTo(3.667, 10.241);
          path.lineTo(12.833, 10.241);
          path.cubicTo(13.717, 10.263, 14.574, 9.933, 15.215, 9.323);
          path.cubicTo(15.856, 8.714, 16.228, 7.875, 16.25, 6.991);
          path.cubicTo(16.272, 6.107, 15.942, 5.25, 15.333, 4.609);
          path.cubicTo(14.723, 3.968, 13.884, 3.596, 13, 3.574);
          path.cubicTo(12.71, 2.6, 12.13, 1.737, 11.338, 1.101);
          path.cubicTo(10.545, 0.465, 9.578, 0.085, 8.564, 0.013);
          path.cubicTo(7.55, -0.06, 6.538, 0.179, 5.664, 0.696);
          path.cubicTo(4.789, 1.213, 4.092, 1.984, 3.667, 2.907);
          path.cubicTo(2.694, 2.907, 1.762, 3.294, 1.074, 3.981);
          path.cubicTo(0.386, 4.669, 0, 5.602, 0, 6.574);
          path.cubicTo(0, 7.546, 0.386, 8.479, 1.074, 9.167);
          path.cubicTo(1.762, 9.854, 2.694, 10.241, 3.667, 10.241);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '5121705':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.5);
        {
          final path = Path();
          path.moveTo(4.167, 7.5);
          path.lineTo(5.833, 9.167);
          path.lineTo(9.167, 5.833);
          path.moveTo(6.667, 0);
          path.lineTo(13.333, 2.5);
          path.lineTo(13.333, 6.667);
          path.cubicTo(13.333, 10.25, 10.417, 13.333, 6.667, 15);
          path.cubicTo(2.917, 13.333, 0, 10.25, 0, 6.667);
          path.lineTo(0, 2.5);
          path.lineTo(6.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '52aa9404':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 5);
        {
          final path = Path();
          path.moveTo(10, 2.5);
          path.lineTo(15, 0);
          path.lineTo(15, 10);
          path.lineTo(10, 7.5);
          path.moveTo(1.667, 0);
          path.lineTo(10, 0);
          path.lineTo(10, 10);
          path.lineTo(1.667, 10);
          path.cubicTo(1.225, 10, 0.801, 9.824, 0.488, 9.512);
          path.cubicTo(0.176, 9.199, 0, 8.775, 0, 8.333);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '53138893':
        canvas.scale(size.width / 30, size.height / 30);
        canvas.save();
        canvas.translate(3.25, 7.139);
        {
          final path = Path();
          path.moveTo(5.5, 15.361);
          path.lineTo(19.25, 15.361);
          path.cubicTo(20.576, 15.394, 21.861, 14.899, 22.822, 13.985);
          path.cubicTo(23.783, 13.071, 24.342, 11.812, 24.375, 10.486);
          path.cubicTo(24.408, 9.16, 23.913, 7.875, 22.999, 6.914);
          path.cubicTo(22.085, 5.953, 20.826, 5.394, 19.5, 5.361);
          path.cubicTo(19.065, 3.9, 18.195, 2.606, 17.007, 1.651);
          path.cubicTo(15.818, 0.697, 14.366, 0.128, 12.846, 0.019);
          path.cubicTo(11.325, -0.09, 9.808, 0.268, 8.495, 1.044);
          path.cubicTo(7.183, 1.819, 6.138, 2.976, 5.5, 4.361);
          path.cubicTo(4.041, 4.361, 2.642, 4.94, 1.611, 5.972);
          path.cubicTo(0.579, 7.003, 0, 8.402, 0, 9.861);
          path.cubicTo(0, 11.32, 0.579, 12.719, 1.611, 13.75);
          path.cubicTo(2.642, 14.782, 4.041, 15.361, 5.5, 15.361);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.063
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '55c953a9':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.563);
        {
          final path = Path();
          path.moveTo(0, 0.771);
          path.lineTo(13.333, 14.104);
          path.moveTo(9.167, 6.604);
          path.lineTo(9.167, 2.438);
          path.cubicTo(9.152, 1.859, 8.938, 1.304, 8.559, 0.866);
          path.cubicTo(8.181, 0.428, 7.662, 0.135, 7.092, 0.036);
          path.cubicTo(6.522, -0.062, 5.935, 0.041, 5.432, 0.327);
          path.cubicTo(4.929, 0.613, 4.541, 1.064, 4.333, 1.604);
          path.moveTo(8.833, 9.104);
          path.cubicTo(8.556, 9.642, 8.092, 10.061, 7.529, 10.283);
          path.cubicTo(6.966, 10.505, 6.341, 10.515, 5.771, 10.312);
          path.cubicTo(5.201, 10.108, 4.724, 9.705, 4.429, 9.176);
          path.cubicTo(4.134, 8.648, 4.041, 8.03, 4.167, 7.438);
          path.lineTo(4.167, 5.771);
          path.moveTo(1.667, 6.604);
          path.lineTo(1.667, 7.438);
          path.cubicTo(1.662, 8.405, 1.938, 9.353, 2.462, 10.166);
          path.cubicTo(2.985, 10.98, 3.733, 11.624, 4.615, 12.021);
          path.cubicTo(5.497, 12.418, 6.475, 12.55, 7.431, 12.402);
          path.cubicTo(8.387, 12.255, 9.279, 11.833, 10, 11.188);
          path.moveTo(11.667, 7.438);
          path.lineTo(11.667, 6.604);
          path.moveTo(6.667, 12.438);
          path.lineTo(6.667, 14.938);
          path.moveTo(4.167, 14.938);
          path.lineTo(9.167, 14.938);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '56894fd6':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 2.306);
        {
          final path = Path();
          path.moveTo(0, 0.694);
          path.lineTo(12, 12.694);
          path.moveTo(8.25, 5.944);
          path.lineTo(8.25, 2.194);
          path.cubicTo(8.237, 1.673, 8.044, 1.173, 7.703, 0.779);
          path.cubicTo(7.363, 0.385, 6.896, 0.121, 6.383, 0.033);
          path.cubicTo(5.87, -0.056, 5.342, 0.037, 4.889, 0.294);
          path.cubicTo(4.436, 0.551, 4.087, 0.958, 3.9, 1.444);
          path.moveTo(7.95, 8.194);
          path.cubicTo(7.7, 8.678, 7.283, 9.055, 6.776, 9.255);
          path.cubicTo(6.269, 9.455, 5.707, 9.464, 5.194, 9.28);
          path.cubicTo(4.681, 9.097, 4.252, 8.734, 3.986, 8.258);
          path.cubicTo(3.721, 7.783, 3.637, 7.227, 3.75, 6.694);
          path.lineTo(3.75, 5.194);
          path.moveTo(1.5, 5.944);
          path.lineTo(1.5, 6.694);
          path.cubicTo(1.496, 7.565, 1.744, 8.417, 2.215, 9.15);
          path.cubicTo(2.686, 9.882, 3.36, 10.461, 4.153, 10.819);
          path.cubicTo(4.947, 11.176, 5.827, 11.295, 6.688, 11.162);
          path.cubicTo(7.548, 11.029, 8.351, 10.649, 9, 10.069);
          path.moveTo(10.5, 6.694);
          path.lineTo(10.5, 5.944);
          path.moveTo(6, 11.194);
          path.lineTo(6, 13.444);
          path.moveTo(3.75, 13.444);
          path.lineTo(8.25, 13.444);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '5ce7aa92':
        canvas.scale(size.width / 13, size.height / 13);
        canvas.save();
        canvas.translate(2.708, 1.083);
        {
          final path = Path();
          path.moveTo(0, 4.333);
          path.lineTo(0, 5.417);
          path.cubicTo(0, 6.422, 0.399, 7.387, 1.111, 8.098);
          path.cubicTo(1.822, 8.809, 2.786, 9.208, 3.792, 9.208);
          path.moveTo(3.792, 9.208);
          path.cubicTo(4.797, 9.208, 5.762, 8.809, 6.473, 8.098);
          path.cubicTo(7.184, 7.387, 7.583, 6.422, 7.583, 5.417);
          path.lineTo(7.583, 4.333);
          path.moveTo(3.792, 9.208);
          path.lineTo(3.792, 10.833);
          path.moveTo(2.167, 10.833);
          path.lineTo(5.417, 10.833);
          path.moveTo(2.167, 1.625);
          path.cubicTo(2.167, 1.194, 2.338, 0.781, 2.643, 0.476);
          path.cubicTo(2.947, 0.171, 3.361, 0, 3.792, 0);
          path.cubicTo(4.223, 0, 4.636, 0.171, 4.941, 0.476);
          path.cubicTo(5.245, 0.781, 5.417, 1.194, 5.417, 1.625);
          path.lineTo(5.417, 4.875);
          path.cubicTo(5.417, 5.306, 5.245, 5.719, 4.941, 6.024);
          path.cubicTo(4.636, 6.329, 4.223, 6.5, 3.792, 6.5);
          path.cubicTo(3.361, 6.5, 2.947, 6.329, 2.643, 6.024);
          path.cubicTo(2.338, 5.719, 2.167, 5.306, 2.167, 4.875);
          path.lineTo(2.167, 1.625);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '62fcec86':
        canvas.scale(size.width / 14, size.height / 14);
        canvas.save();
        canvas.translate(2.917, 3.5);
        {
          final path = Path();
          path.moveTo(0, 3.5);
          path.lineTo(2.333, 5.833);
          path.lineTo(8.167, 0);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.962
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '689fbbf2':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(2.25, 3.75);
        {
          final path = Path();
          path.moveTo(0.75, 1.5);
          path.lineTo(6.75, 6);
          path.lineTo(12.75, 1.5);
          path.moveTo(0.75, 0);
          path.lineTo(12.75, 0);
          path.cubicTo(12.949, 0, 13.14, 0.079, 13.28, 0.22);
          path.cubicTo(13.421, 0.36, 13.5, 0.551, 13.5, 0.75);
          path.lineTo(13.5, 9.75);
          path.lineTo(0, 9.75);
          path.lineTo(0, 0.75);
          path.cubicTo(0, 0.551, 0.079, 0.36, 0.22, 0.22);
          path.cubicTo(0.36, 0.079, 0.551, 0, 0.75, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '6ae8727f':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.508, 2.5);
        {
          final path = Path();
          path.moveTo(4.158, 9.167);
          path.cubicTo(4.474, 9.779, 4.952, 10.292, 5.54, 10.651);
          path.cubicTo(6.128, 11.009, 6.803, 11.199, 7.492, 11.199);
          path.cubicTo(8.18, 11.199, 8.856, 11.009, 9.444, 10.651);
          path.cubicTo(10.032, 10.292, 10.51, 9.779, 10.825, 9.167);
          path.moveTo(4.992, 5);
          path.lineTo(5, 5);
          path.moveTo(9.992, 5);
          path.lineTo(10, 5);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '6b22afd9':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 5);
        {
          final path = Path();
          path.moveTo(10, 2.5);
          path.lineTo(15, 0);
          path.lineTo(15, 10);
          path.lineTo(10, 7.5);
          path.moveTo(1.667, 0);
          path.lineTo(10, 0);
          path.lineTo(10, 10);
          path.lineTo(1.667, 10);
          path.cubicTo(1.225, 10, 0.801, 9.824, 0.488, 9.512);
          path.cubicTo(0.176, 9.199, 0, 8.775, 0, 8.333);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '6d440f0e':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.508, 2.5);
        {
          final path = Path();
          path.moveTo(4.158, 9.167);
          path.cubicTo(4.474, 9.779, 4.952, 10.292, 5.54, 10.651);
          path.cubicTo(6.128, 11.009, 6.803, 11.199, 7.492, 11.199);
          path.cubicTo(8.18, 11.199, 8.856, 11.009, 9.444, 10.651);
          path.cubicTo(10.032, 10.292, 10.51, 9.779, 10.825, 9.167);
          path.moveTo(4.992, 5);
          path.lineTo(5, 5);
          path.moveTo(9.992, 5);
          path.lineTo(10, 5);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '73f3c687':
        canvas.scale(size.width / 19, size.height / 19);
        canvas.save();
        canvas.translate(1.583, 3.958);
        {
          final path = Path();
          path.moveTo(2.375, 0);
          path.lineTo(8.708, 0);
          path.cubicTo(10.02, 0, 11.083, 1.063, 11.083, 2.375);
          path.lineTo(11.083, 8.708);
          path.cubicTo(11.083, 10.02, 10.02, 11.083, 8.708, 11.083);
          path.lineTo(2.375, 11.083);
          path.cubicTo(1.063, 11.083, 0, 10.02, 0, 8.708);
          path.lineTo(0, 2.375);
          path.cubicTo(0, 1.063, 1.063, 0, 2.375, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(12.667, 5.542);
        {
          final path = Path();
          path.moveTo(0, 2.375);
          path.lineTo(3.958, 0);
          path.lineTo(3.958, 7.917);
          path.lineTo(0, 5.542);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '757d9308':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(5, 1.667);
        {
          final path = Path();
          path.moveTo(4.167, 14.167);
          path.lineTo(5.833, 14.167);
          path.moveTo(0.833, 0);
          path.lineTo(9.167, 0);
          path.cubicTo(9.388, 0, 9.6, 0.088, 9.756, 0.244);
          path.cubicTo(9.912, 0.4, 10, 0.612, 10, 0.833);
          path.lineTo(10, 15.833);
          path.cubicTo(10, 16.054, 9.912, 16.266, 9.756, 16.423);
          path.cubicTo(9.6, 16.579, 9.388, 16.667, 9.167, 16.667);
          path.lineTo(0.833, 16.667);
          path.cubicTo(0.612, 16.667, 0.4, 16.579, 0.244, 16.423);
          path.cubicTo(0.088, 16.266, 0, 16.054, 0, 15.833);
          path.lineTo(0, 0.833);
          path.cubicTo(0, 0.612, 0.088, 0.4, 0.244, 0.244);
          path.cubicTo(0.4, 0.088, 0.612, 0, 0.833, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '75e1aeec':
        canvas.scale(size.width / 16, size.height / 16);
        canvas.save();
        canvas.translate(1.333, 2.667);
        {
          final path = Path();
          path.moveTo(4, 11.333);
          path.lineTo(9.333, 11.333);
          path.moveTo(6.667, 8.667);
          path.lineTo(6.667, 11.333);
          path.moveTo(4.667, 4.667);
          path.lineTo(6.667, 2.667);
          path.moveTo(6.667, 2.667);
          path.lineTo(8.667, 4.667);
          path.moveTo(6.667, 2.667);
          path.lineTo(6.667, 6.667);
          path.moveTo(0, 0);
          path.lineTo(13.333, 0);
          path.lineTo(13.333, 8.667);
          path.lineTo(0, 8.667);
          path.lineTo(0, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '7932309d':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(5, 2.5);
        {
          final path = Path();
          path.moveTo(0, 6.667);
          path.lineTo(0, 7.5);
          path.cubicTo(0, 8.826, 0.527, 10.098, 1.464, 11.036);
          path.cubicTo(2.402, 11.973, 3.674, 12.5, 5, 12.5);
          path.moveTo(5, 12.5);
          path.cubicTo(6.326, 12.5, 7.598, 11.973, 8.536, 11.036);
          path.cubicTo(9.473, 10.098, 10, 8.826, 10, 7.5);
          path.lineTo(10, 6.667);
          path.moveTo(5, 12.5);
          path.lineTo(5, 15);
          path.moveTo(2.5, 15);
          path.lineTo(7.5, 15);
          path.moveTo(5, 0);
          path.cubicTo(4.337, 0, 3.701, 0.263, 3.232, 0.732);
          path.cubicTo(2.763, 1.201, 2.5, 1.837, 2.5, 2.5);
          path.lineTo(2.5, 7.5);
          path.cubicTo(2.5, 8.163, 2.763, 8.799, 3.232, 9.268);
          path.cubicTo(3.701, 9.737, 4.337, 10, 5, 10);
          path.cubicTo(5.663, 10, 6.299, 9.737, 6.768, 9.268);
          path.cubicTo(7.237, 8.799, 7.5, 8.163, 7.5, 7.5);
          path.lineTo(7.5, 2.5);
          path.cubicTo(7.5, 1.837, 7.237, 1.201, 6.768, 0.732);
          path.cubicTo(6.299, 0.263, 5.663, 0, 5, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '7f772e18':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.112, 1.25);
        {
          final path = Path();
          path.moveTo(3.555, 7.917);
          path.lineTo(3.555, 2.917);
          path.cubicTo(3.555, 2.585, 3.686, 2.267, 3.921, 2.033);
          path.cubicTo(4.155, 1.798, 4.473, 1.667, 4.805, 1.667);
          path.cubicTo(5.136, 1.667, 5.454, 1.798, 5.688, 2.033);
          path.cubicTo(5.923, 2.267, 6.055, 2.585, 6.055, 2.917);
          path.lineTo(6.055, 7.083);
          path.lineTo(6.055, 1.25);
          path.cubicTo(6.055, 0.918, 6.186, 0.601, 6.421, 0.366);
          path.cubicTo(6.655, 0.132, 6.973, 0, 7.305, 0);
          path.cubicTo(7.636, 0, 7.954, 0.132, 8.188, 0.366);
          path.cubicTo(8.423, 0.601, 8.555, 0.918, 8.555, 1.25);
          path.lineTo(8.555, 7.083);
          path.lineTo(8.555, 2.083);
          path.cubicTo(8.555, 1.752, 8.686, 1.434, 8.921, 1.199);
          path.cubicTo(9.155, 0.965, 9.473, 0.833, 9.805, 0.833);
          path.cubicTo(10.136, 0.833, 10.454, 0.965, 10.688, 1.199);
          path.cubicTo(10.923, 1.434, 11.055, 1.752, 11.055, 2.083);
          path.lineTo(11.055, 8.75);
          path.lineTo(11.055, 5.417);
          path.cubicTo(11.055, 5.085, 11.186, 4.767, 11.421, 4.533);
          path.cubicTo(11.655, 4.298, 11.973, 4.167, 12.305, 4.167);
          path.cubicTo(12.636, 4.167, 12.954, 4.298, 13.188, 4.533);
          path.cubicTo(13.423, 4.767, 13.555, 5.085, 13.555, 5.417);
          path.lineTo(13.555, 11.25);
          path.cubicTo(13.555, 12.576, 13.028, 13.848, 12.09, 14.786);
          path.cubicTo(11.152, 15.723, 9.881, 16.25, 8.555, 16.25);
          path.lineTo(7.721, 16.25);
          path.cubicTo(6.91, 16.267, 6.106, 16.086, 5.38, 15.723);
          path.cubicTo(4.654, 15.36, 4.028, 14.826, 3.555, 14.167);
          path.lineTo(0.221, 9.583);
          path.cubicTo(0.049, 9.334, -0.026, 9.031, 0.008, 8.731);
          path.cubicTo(0.043, 8.43, 0.185, 8.152, 0.409, 7.948);
          path.cubicTo(0.633, 7.745, 0.923, 7.629, 1.226, 7.624);
          path.cubicTo(1.528, 7.618, 1.823, 7.722, 2.055, 7.917);
          path.lineTo(3.555, 9.583);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '7fdd3071':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(7.5, 5);
          path.cubicTo(6.837, 5, 6.201, 5.263, 5.732, 5.732);
          path.cubicTo(5.263, 6.201, 5, 6.837, 5, 7.5);
          path.cubicTo(5, 8.163, 5.263, 8.799, 5.732, 9.268);
          path.cubicTo(6.201, 9.737, 6.837, 10, 7.5, 10);
          path.cubicTo(8.163, 10, 8.799, 9.737, 9.268, 9.268);
          path.cubicTo(9.737, 8.799, 10, 8.163, 10, 7.5);
          path.cubicTo(10, 6.837, 9.737, 6.201, 9.268, 5.732);
          path.cubicTo(8.799, 5.263, 8.163, 5, 7.5, 5);
          path.close();
          path.moveTo(7.5, 0);
          path.cubicTo(6.515, 0, 5.54, 0.194, 4.63, 0.571);
          path.cubicTo(3.72, 0.948, 2.893, 1.5, 2.197, 2.197);
          path.cubicTo(1.5, 2.893, 0.948, 3.72, 0.571, 4.63);
          path.cubicTo(0.194, 5.54, 0, 6.515, 0, 7.5);
          path.cubicTo(0, 8.485, 0.194, 9.46, 0.571, 10.37);
          path.cubicTo(0.948, 11.28, 1.5, 12.107, 2.197, 12.803);
          path.cubicTo(2.893, 13.5, 3.72, 14.052, 4.63, 14.429);
          path.cubicTo(5.54, 14.806, 6.515, 15, 7.5, 15);
          path.cubicTo(9.489, 15, 11.397, 14.21, 12.803, 12.803);
          path.cubicTo(14.21, 11.397, 15, 9.489, 15, 7.5);
          path.cubicTo(15, 5.511, 14.21, 3.603, 12.803, 2.197);
          path.cubicTo(11.397, 0.79, 9.489, 0, 7.5, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '82c6e64f':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.917, 1.667);
        {
          final path = Path();
          path.moveTo(12.083, 12.5);
          path.lineTo(13, 14.917);
          path.lineTo(15.417, 15.833);
          path.lineTo(13, 16.75);
          path.moveTo(2.083, 0);
          path.lineTo(2.083, 4.167);
          path.moveTo(0, 2.083);
          path.lineTo(4.167, 2.083);
          path.moveTo(7.083, 0);
          path.lineTo(8.833, 5);
          path.lineTo(13.75, 6.667);
          path.lineTo(8.833, 8.333);
          path.lineTo(7.083, 13.333);
          path.lineTo(5.333, 8.333);
          path.lineTo(0.417, 6.667);
          path.lineTo(5.333, 5);
          path.lineTo(7.083, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '838cb49c':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 3.065);
        {
          final path = Path();
          path.moveTo(12.5, 6.518);
          path.cubicTo(12.5, 8.176, 11.842, 9.765, 10.669, 10.937);
          path.cubicTo(9.497, 12.109, 7.908, 12.768, 6.25, 12.768);
          path.lineTo(0, 12.768);
          path.lineTo(1.333, 10.101);
          path.cubicTo(0.713, 9.308, 0.293, 8.377, 0.11, 7.387);
          path.cubicTo(-0.073, 6.396, -0.014, 5.376, 0.282, 4.414);
          path.cubicTo(0.577, 3.451, 1.101, 2.574, 1.809, 1.858);
          path.cubicTo(2.517, 1.141, 3.387, 0.607, 4.346, 0.299);
          path.cubicTo(5.305, -0.009, 6.324, -0.08, 7.316, 0.091);
          path.cubicTo(8.309, 0.262, 9.245, 0.67, 10.046, 1.28);
          path.cubicTo(10.847, 1.891, 11.488, 2.686, 11.915, 3.598);
          path.cubicTo(12.343, 4.51, 12.543, 5.512, 12.5, 6.518);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '8a71e014':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.177, 3.261);
        {
          final path = Path();
          path.moveTo(7.823, 13.406);
          path.lineTo(1.156, 6.74);
          path.cubicTo(0.416, 5.999, 0, 4.995, 0, 3.948);
          path.cubicTo(0, 2.901, 0.416, 1.897, 1.156, 1.156);
          path.cubicTo(1.897, 0.416, 2.901, 0, 3.948, 0);
          path.cubicTo(4.995, 0, 5.999, 0.416, 6.74, 1.156);
          path.lineTo(7.823, 2.24);
          path.lineTo(8.906, 1.156);
          path.cubicTo(9.647, 0.416, 10.651, 0, 11.698, 0);
          path.cubicTo(12.745, 0, 13.749, 0.416, 14.49, 1.156);
          path.cubicTo(15.23, 1.897, 15.646, 2.901, 15.646, 3.948);
          path.cubicTo(15.646, 4.995, 15.23, 5.999, 14.49, 6.74);
          path.lineTo(7.823, 13.406);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '8dd23d1a':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(1.5, 2.25);
        {
          final path = Path();
          path.moveTo(15, 0);
          path.lineTo(5.25, 9);
          path.moveTo(15, 0);
          path.lineTo(9.75, 14.25);
          path.lineTo(6, 8.25);
          path.lineTo(0, 5.25);
          path.lineTo(15, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '8ddebb7c':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(3.542, 2.833);
        {
          final path = Path();
          path.moveTo(3.542, 5.313);
          path.lineTo(3.549, 5.313);
          path.moveTo(6.028, 5.313);
          path.lineTo(6.035, 5.313);
          path.moveTo(8.514, 5.313);
          path.lineTo(8.521, 5.313);
          path.moveTo(11.333, 5.313);
          path.cubicTo(11.333, 6.721, 10.774, 8.073, 9.777, 9.069);
          path.cubicTo(8.781, 10.065, 7.43, 10.625, 6.021, 10.625);
          path.lineTo(0, 10.625);
          path.lineTo(1.062, 7.438);
          path.cubicTo(0.726, 6.701, 0.562, 5.896, 0.584, 5.086);
          path.cubicTo(0.606, 4.276, 0.812, 3.482, 1.188, 2.764);
          path.cubicTo(1.564, 2.047, 2.1, 1.424, 2.753, 0.945);
          path.cubicTo(3.406, 0.466, 4.161, 0.143, 4.958, 0);
          path.lineTo(6.021, 0);
          path.cubicTo(7.43, 0, 8.781, 0.56, 9.777, 1.556);
          path.cubicTo(10.774, 2.552, 11.333, 3.904, 11.333, 5.313);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.275
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '8ff379e6':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 2.25);
        {
          final path = Path();
          path.moveTo(6, 9);
          path.lineTo(6, 0);
          path.moveTo(6, 0);
          path.lineTo(3, 3);
          path.moveTo(6, 0);
          path.lineTo(9, 3);
          path.moveTo(0, 5.25);
          path.lineTo(0, 11.25);
          path.cubicTo(0, 11.648, 0.158, 12.029, 0.439, 12.311);
          path.cubicTo(0.721, 12.592, 1.102, 12.75, 1.5, 12.75);
          path.lineTo(10.5, 12.75);
          path.cubicTo(10.898, 12.75, 11.279, 12.592, 11.561, 12.311);
          path.cubicTo(11.842, 12.029, 12, 11.648, 12, 11.25);
          path.lineTo(12, 5.25);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '9110e7da':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 1.667);
        {
          final path = Path();
          path.moveTo(9.167, 5);
          path.lineTo(10.833, 2.5);
          path.moveTo(12.5, 7.5);
          path.lineTo(15, 6.667);
          path.moveTo(7.5, 2.5);
          path.lineTo(8.333, 0);
          path.moveTo(12.5, 2.5);
          path.lineTo(12.508, 2.5);
          path.moveTo(2.5, 0.833);
          path.lineTo(2.508, 0.833);
          path.moveTo(0, 15);
          path.lineTo(3.333, 4.167);
          path.lineTo(10.833, 11.667);
          path.lineTo(0, 15);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '957ec7e8':
        canvas.scale(size.width / 13, size.height / 13);
        canvas.save();
        canvas.translate(1.625, 1.625);
        {
          final path = Path();
          path.moveTo(5.958, 0);
          path.lineTo(9.75, 3.792);
          path.lineTo(8.125, 4.333);
          path.lineTo(6.5, 5.958);
          path.lineTo(6.5, 7.583);
          path.lineTo(5.417, 8.125);
          path.lineTo(3.792, 5.958);
          path.lineTo(1.625, 4.333);
          path.lineTo(2.167, 3.25);
          path.lineTo(3.792, 3.25);
          path.lineTo(5.417, 1.625);
          path.lineTo(5.958, 0);
          path.close();
          path.moveTo(3.792, 5.958);
          path.lineTo(0, 9.75);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '978f5cd4':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 2.5);
        {
          final path = Path();
          path.moveTo(7.5, 6.667);
          path.lineTo(7.5, 10.833);
          path.moveTo(7.5, 4.167);
          path.lineTo(7.508, 4.167);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '98e3f4dd':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(5.833, 11.667);
          path.lineTo(4.167, 14.167);
          path.moveTo(9.167, 11.667);
          path.lineTo(10.833, 14.167);
          path.moveTo(3.333, 7.5);
          path.lineTo(5.833, 5);
          path.lineTo(7.5, 6.667);
          path.lineTo(10.833, 3.333);
          path.moveTo(1.667, 0);
          path.lineTo(13.333, 0);
          path.cubicTo(13.775, 0, 14.199, 0.176, 14.512, 0.488);
          path.cubicTo(14.824, 0.801, 15, 1.225, 15, 1.667);
          path.lineTo(15, 10);
          path.cubicTo(15, 10.442, 14.824, 10.866, 14.512, 11.179);
          path.cubicTo(14.199, 11.491, 13.775, 11.667, 13.333, 11.667);
          path.lineTo(1.667, 11.667);
          path.cubicTo(1.225, 11.667, 0.801, 11.491, 0.488, 11.179);
          path.cubicTo(0.176, 10.866, 0, 10.442, 0, 10);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '9ab7a360':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.744, 1.911);
        {
          final path = Path();
          path.moveTo(5.589, 8.923);
          path.lineTo(8.923, 5.589);
          path.moveTo(3.923, 8.923);
          path.lineTo(1.423, 11.423);
          path.cubicTo(1.062, 11.595, 0.747, 11.851, 0.506, 12.17);
          path.cubicTo(0.265, 12.489, 0.104, 12.862, 0.036, 13.256);
          path.cubicTo(-0.032, 13.65, -0.004, 14.055, 0.117, 14.436);
          path.cubicTo(0.239, 14.817, 0.449, 15.163, 0.732, 15.446);
          path.cubicTo(1.015, 15.729, 1.362, 15.94, 1.743, 16.061);
          path.cubicTo(2.124, 16.182, 2.529, 16.21, 2.923, 16.143);
          path.cubicTo(3.317, 16.075, 3.689, 15.914, 4.008, 15.672);
          path.cubicTo(4.327, 15.431, 4.584, 15.117, 4.756, 14.756);
          path.lineTo(7.256, 12.256);
          path.moveTo(7.256, 3.923);
          path.lineTo(9.756, 1.423);
          path.cubicTo(9.928, 1.062, 10.185, 0.747, 10.504, 0.506);
          path.cubicTo(10.823, 0.265, 11.195, 0.104, 11.589, 0.036);
          path.cubicTo(11.983, -0.032, 12.388, -0.004, 12.769, 0.117);
          path.cubicTo(13.15, 0.239, 13.497, 0.449, 13.78, 0.732);
          path.cubicTo(14.062, 1.015, 14.273, 1.362, 14.394, 1.743);
          path.cubicTo(14.516, 2.124, 14.543, 2.529, 14.476, 2.923);
          path.cubicTo(14.408, 3.317, 14.247, 3.689, 14.006, 4.008);
          path.cubicTo(13.764, 4.327, 13.45, 4.584, 13.089, 4.756);
          path.lineTo(10.589, 7.256);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '9fc0aef':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 2.25);
        {
          final path = Path();
          path.moveTo(3.75, 13.5);
          path.lineTo(0, 13.5);
          path.lineTo(0, 0);
          path.lineTo(9, 0);
          path.lineTo(9, 3.75);
          path.moveTo(9, 9.75);
          path.lineTo(9, 13.5);
          path.lineTo(6.75, 13.5);
          path.moveTo(4.5, 6.75);
          path.lineTo(13.5, 6.75);
          path.moveTo(13.5, 6.75);
          path.lineTo(10.5, 3.75);
          path.moveTo(13.5, 6.75);
          path.lineTo(10.5, 9.75);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case '9fe3867d':
        canvas.scale(size.width / 12, size.height / 12);
        canvas.save();
        canvas.translate(1.5, 1.114);
        {
          final path = Path();
          path.moveTo(3, 3.386);
          path.lineTo(3, 4.386);
          path.cubicTo(3.021, 4.665, 3.121, 4.933, 3.286, 5.159);
          path.cubicTo(3.452, 5.385, 3.678, 5.56, 3.939, 5.664);
          path.cubicTo(4.199, 5.769, 4.483, 5.798, 4.759, 5.748);
          path.cubicTo(5.035, 5.699, 5.292, 5.574, 5.5, 5.386);
          path.moveTo(6, 3.886);
          path.lineTo(6, 1.386);
          path.cubicTo(5.979, 1.106, 5.879, 0.838, 5.714, 0.612);
          path.cubicTo(5.548, 0.386, 5.322, 0.211, 5.061, 0.107);
          path.cubicTo(4.801, 0.003, 4.517, -0.026, 4.241, 0.023);
          path.cubicTo(3.965, 0.073, 3.708, 0.198, 3.5, 0.386);
          path.moveTo(1, 4.386);
          path.cubicTo(0.976, 5.036, 1.134, 5.68, 1.455, 6.246);
          path.cubicTo(1.777, 6.812, 2.25, 7.276, 2.822, 7.588);
          path.cubicTo(3.393, 7.9, 4.04, 8.046, 4.69, 8.01);
          path.cubicTo(5.339, 7.974, 5.966, 7.758, 6.5, 7.386);
          path.moveTo(8, 4.386);
          path.lineTo(8, 4.886);
          path.cubicTo(7.999, 5.225, 7.948, 5.562, 7.85, 5.886);
          path.moveTo(4.5, 8.386);
          path.lineTo(4.5, 9.886);
          path.moveTo(3, 9.886);
          path.lineTo(6, 9.886);
          path.moveTo(0, 0.386);
          path.lineTo(9, 9.386);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'a4eead8':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 2.25);
        {
          final path = Path();
          path.moveTo(3, 5.25);
          path.lineTo(3, 3);
          path.cubicTo(3, 2.204, 3.316, 1.441, 3.879, 0.879);
          path.cubicTo(4.441, 0.316, 5.204, 0, 6, 0);
          path.cubicTo(6.796, 0, 7.559, 0.316, 8.121, 0.879);
          path.cubicTo(8.684, 1.441, 9, 2.204, 9, 3);
          path.lineTo(9, 5.25);
          path.moveTo(6, 8.25);
          path.lineTo(6, 9.75);
          path.moveTo(1.5, 5.25);
          path.lineTo(10.5, 5.25);
          path.cubicTo(10.898, 5.25, 11.279, 5.408, 11.561, 5.689);
          path.cubicTo(11.842, 5.971, 12, 6.352, 12, 6.75);
          path.lineTo(12, 12);
          path.lineTo(0, 12);
          path.lineTo(0, 6.75);
          path.cubicTo(0, 6.352, 0.158, 5.971, 0.439, 5.689);
          path.cubicTo(0.721, 5.408, 1.102, 5.25, 1.5, 5.25);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ac437e68':
        canvas.scale(size.width / 26, size.height / 26);
        canvas.save();
        canvas.translate(4.333, 3.331);
        {
          final path = Path();
          path.moveTo(0, 1.003);
          path.lineTo(17.333, 18.336);
          path.moveTo(11.917, 8.586);
          path.lineTo(11.917, 3.169);
          path.cubicTo(11.898, 2.417, 11.619, 1.695, 11.127, 1.125);
          path.cubicTo(10.635, 0.556, 9.961, 0.175, 9.22, 0.047);
          path.cubicTo(8.478, -0.081, 7.716, 0.053, 7.062, 0.425);
          path.cubicTo(6.408, 0.796, 5.903, 1.383, 5.633, 2.086);
          path.moveTo(11.483, 11.836);
          path.cubicTo(11.122, 12.535, 10.52, 13.079, 9.788, 13.368);
          path.cubicTo(9.056, 13.657, 8.244, 13.67, 7.503, 13.405);
          path.cubicTo(6.762, 13.14, 6.142, 12.616, 5.758, 11.929);
          path.cubicTo(5.375, 11.242, 5.253, 10.439, 5.417, 9.669);
          path.lineTo(5.417, 7.503);
          path.moveTo(2.167, 8.586);
          path.lineTo(2.167, 9.669);
          path.cubicTo(2.161, 10.927, 2.52, 12.159, 3.2, 13.216);
          path.cubicTo(3.88, 14.273, 4.853, 15.111, 5.999, 15.627);
          path.cubicTo(7.146, 16.143, 8.417, 16.315, 9.66, 16.123);
          path.cubicTo(10.903, 15.931, 12.063, 15.382, 13, 14.544);
          path.moveTo(15.167, 9.669);
          path.lineTo(15.167, 8.586);
          path.moveTo(8.667, 16.169);
          path.lineTo(8.667, 19.419);
          path.moveTo(5.417, 19.419);
          path.lineTo(11.917, 19.419);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.788
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'addb0fa8':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(0.833, 10.833);
          path.lineTo(5, 6.667);
          path.lineTo(8.333, 10);
          path.lineTo(10.833, 7.5);
          path.lineTo(14.167, 10.833);
          path.moveTo(10.833, 4.167);
          path.lineTo(10.842, 4.167);
          path.moveTo(1.667, 0);
          path.lineTo(13.333, 0);
          path.cubicTo(13.775, 0, 14.199, 0.176, 14.512, 0.488);
          path.cubicTo(14.824, 0.801, 15, 1.225, 15, 1.667);
          path.lineTo(15, 11.667);
          path.cubicTo(15, 12.109, 14.824, 12.533, 14.512, 12.845);
          path.cubicTo(14.199, 13.158, 13.775, 13.333, 13.333, 13.333);
          path.lineTo(1.667, 13.333);
          path.cubicTo(1.225, 13.333, 0.801, 13.158, 0.488, 12.845);
          path.cubicTo(0.176, 12.533, 0, 12.109, 0, 11.667);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'af85ecf9':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(5.833, 11.667);
          path.lineTo(4.167, 14.167);
          path.moveTo(9.167, 11.667);
          path.lineTo(10.833, 14.167);
          path.moveTo(3.333, 7.5);
          path.lineTo(5.833, 5);
          path.lineTo(7.5, 6.667);
          path.lineTo(10.833, 3.333);
          path.moveTo(1.667, 0);
          path.lineTo(13.333, 0);
          path.cubicTo(13.775, 0, 14.199, 0.176, 14.512, 0.488);
          path.cubicTo(14.824, 0.801, 15, 1.225, 15, 1.667);
          path.lineTo(15, 10);
          path.cubicTo(15, 10.442, 14.824, 10.866, 14.512, 11.179);
          path.cubicTo(14.199, 11.491, 13.775, 11.667, 13.333, 11.667);
          path.lineTo(1.667, 11.667);
          path.cubicTo(1.225, 11.667, 0.801, 11.491, 0.488, 11.179);
          path.cubicTo(0.176, 10.866, 0, 10.442, 0, 10);
          path.lineTo(0, 1.667);
          path.cubicTo(0, 1.225, 0.176, 0.801, 0.488, 0.488);
          path.cubicTo(0.801, 0.176, 1.225, 0, 1.667, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'b306404f':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.5);
        {
          final path = Path();
          path.moveTo(3.333, 5.833);
          path.lineTo(3.333, 3.333);
          path.cubicTo(3.333, 2.449, 3.685, 1.601, 4.31, 0.976);
          path.cubicTo(4.935, 0.351, 5.783, 0, 6.667, 0);
          path.cubicTo(7.551, 0, 8.399, 0.351, 9.024, 0.976);
          path.cubicTo(9.649, 1.601, 10, 2.449, 10, 3.333);
          path.lineTo(10, 5.833);
          path.moveTo(6.667, 9.167);
          path.lineTo(6.667, 10.833);
          path.moveTo(1.667, 5.833);
          path.lineTo(11.667, 5.833);
          path.cubicTo(12.109, 5.833, 12.533, 6.009, 12.845, 6.321);
          path.cubicTo(13.158, 6.634, 13.333, 7.058, 13.333, 7.5);
          path.lineTo(13.333, 13.333);
          path.lineTo(0, 13.333);
          path.lineTo(0, 7.5);
          path.cubicTo(0, 7.058, 0.176, 6.634, 0.488, 6.321);
          path.cubicTo(0.801, 6.009, 1.225, 5.833, 1.667, 5.833);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'b7c96cd0':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(6.75, 4.5);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(4.5, 4.5);
          path.lineTo(0, 9);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'bc06cca':
        canvas.scale(size.width / 23, size.height / 23);
        canvas.save();
        canvas.translate(3.354, 1.917);
        {
          final path = Path();
          path.moveTo(13.896, 14.375);
          path.lineTo(14.95, 17.154);
          path.lineTo(17.729, 18.208);
          path.lineTo(14.95, 19.263);
          path.moveTo(2.396, 0);
          path.lineTo(2.396, 4.792);
          path.moveTo(0, 2.396);
          path.lineTo(4.792, 2.396);
          path.moveTo(8.146, 0);
          path.lineTo(10.158, 5.75);
          path.lineTo(15.812, 7.667);
          path.lineTo(10.158, 9.583);
          path.lineTo(8.146, 15.333);
          path.lineTo(6.133, 9.583);
          path.lineTo(0.479, 7.667);
          path.lineTo(6.133, 5.75);
          path.lineTo(8.146, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.581
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'c4b77180':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(5, 5);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(10, 10);
          path.moveTo(10, 0);
          path.lineTo(0, 10);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'c8537c1f':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(0, 1.667);
          path.lineTo(4.167, 5);
          path.lineTo(7.5, 0);
          path.lineTo(10.833, 5);
          path.lineTo(15, 1.667);
          path.lineTo(13.333, 11.667);
          path.lineTo(1.667, 11.667);
          path.lineTo(0, 1.667);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'caae7901':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 1.667);
        {
          final path = Path();
          path.moveTo(9.167, 5);
          path.lineTo(10.833, 2.5);
          path.moveTo(12.5, 7.5);
          path.lineTo(15, 6.667);
          path.moveTo(7.5, 2.5);
          path.lineTo(8.333, 0);
          path.moveTo(12.5, 2.5);
          path.lineTo(12.508, 2.5);
          path.moveTo(2.5, 0.833);
          path.lineTo(2.508, 0.833);
          path.moveTo(0, 15);
          path.lineTo(3.333, 4.167);
          path.lineTo(10.833, 11.667);
          path.lineTo(0, 15);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ced926e6':
        canvas.scale(size.width / 15, size.height / 15);
        canvas.save();
        canvas.translate(1.875, 1.875);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(4.375, 0);
          path.lineTo(4.375, 4.375);
          path.lineTo(0, 4.375);
          path.lineTo(0, 0);
          path.close();
          path.moveTo(6.875, 0);
          path.lineTo(11.25, 0);
          path.lineTo(11.25, 4.375);
          path.lineTo(6.875, 4.375);
          path.lineTo(6.875, 0);
          path.close();
          path.moveTo(0, 6.875);
          path.lineTo(4.375, 6.875);
          path.lineTo(4.375, 11.25);
          path.lineTo(0, 11.25);
          path.lineTo(0, 6.875);
          path.close();
          path.moveTo(6.875, 6.875);
          path.lineTo(11.25, 6.875);
          path.lineTo(11.25, 11.25);
          path.lineTo(6.875, 11.25);
          path.lineTo(6.875, 6.875);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.125
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd07190e9':
        canvas.scale(size.width / 13, size.height / 13);
        canvas.save();
        canvas.translate(3.25, 2.708);
        {
          final path = Path();
          path.moveTo(3.25, 1.625);
          path.cubicTo(3.25, 2.522, 2.522, 3.25, 1.625, 3.25);
          path.cubicTo(0.728, 3.25, 0, 2.522, 0, 1.625);
          path.cubicTo(0, 0.728, 0.728, 0, 1.625, 0);
          path.cubicTo(2.522, 0, 3.25, 0.728, 3.25, 1.625);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(1.083, 2.708);
        {
          final path = Path();
          path.moveTo(0, 8.125);
          path.lineTo(0, 7.042);
          path.cubicTo(0, 6.467, 0.228, 5.916, 0.635, 5.51);
          path.cubicTo(1.041, 5.103, 1.592, 4.875, 2.167, 4.875);
          path.lineTo(5.417, 4.875);
          path.cubicTo(5.991, 4.875, 6.542, 5.103, 6.949, 5.51);
          path.cubicTo(7.355, 5.916, 7.583, 6.467, 7.583, 7.042);
          path.lineTo(7.583, 8.125);
          path.moveTo(7.583, 0);
          path.cubicTo(8.014, 0, 8.428, 0.171, 8.732, 0.476);
          path.cubicTo(9.037, 0.781, 9.208, 1.194, 9.208, 1.625);
          path.cubicTo(9.208, 2.056, 9.037, 2.469, 8.732, 2.774);
          path.cubicTo(8.428, 3.079, 8.014, 3.25, 7.583, 3.25);
          path.moveTo(10.833, 8.125);
          path.lineTo(10.833, 7.042);
          path.cubicTo(10.849, 6.55, 10.696, 6.067, 10.401, 5.673);
          path.cubicTo(10.106, 5.279, 9.685, 4.998, 9.208, 4.875);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.975
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd2aa9561':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3.75, 4.5);
        {
          final path = Path();
          path.moveTo(0, 4.5);
          path.lineTo(3, 7.5);
          path.lineTo(10.5, 0);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd3ac09fa':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 4.167);
        {
          final path = Path();
          path.moveTo(5.833, 0);
          path.lineTo(5.833, 11.667);
          path.moveTo(0, 5.833);
          path.lineTo(11.667, 5.833);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd3ccb2d1':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 2.5);
        {
          final path = Path();
          path.moveTo(8.333, 1.667);
          path.lineTo(8.333, 0);
          path.lineTo(0, 0);
          path.lineTo(0, 10.833);
          path.lineTo(0.833, 10.833);
          path.moveTo(3.333, 4.167);
          path.lineTo(11.667, 4.167);
          path.lineTo(11.667, 14.167);
          path.lineTo(3.333, 14.167);
          path.lineTo(3.333, 4.167);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd6fec349':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 5);
        {
          final path = Path();
          path.moveTo(0, 5);
          path.lineTo(3.333, 8.333);
          path.lineTo(11.667, 0);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd718e72f':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 2.5);
        {
          final path = Path();
          path.moveTo(6.667, 2.5);
          path.lineTo(0, 2.5);
          path.lineTo(0, 14.167);
          path.lineTo(11.667, 14.167);
          path.lineTo(11.667, 7.5);
          path.moveTo(5, 9.167);
          path.lineTo(5.833, 5.833);
          path.lineTo(11.667, 0);
          path.lineTo(14.167, 2.5);
          path.lineTo(8.333, 8.333);
          path.lineTo(5, 9.167);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd804ab58':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 4.167);
        {
          final path = Path();
          path.moveTo(10, 2.5);
          path.cubicTo(10.875, 3.389, 11.366, 4.586, 11.366, 5.833);
          path.cubicTo(11.366, 7.081, 10.875, 8.278, 10, 9.167);
          path.moveTo(11.667, 0.833);
          path.cubicTo(12.97, 2.171, 13.699, 3.966, 13.699, 5.833);
          path.cubicTo(13.699, 7.701, 12.97, 9.495, 11.667, 10.833);
          path.moveTo(0, 3.333);
          path.lineTo(3.333, 3.333);
          path.lineTo(7.5, 0);
          path.lineTo(7.5, 11.667);
          path.lineTo(3.333, 8.333);
          path.lineTo(0, 8.333);
          path.lineTo(0, 3.333);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'd9d47b92':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(7.5, 10);
          path.lineTo(7.5, 13.333);
          path.moveTo(4.167, 13.333);
          path.lineTo(10.833, 13.333);
          path.moveTo(0.833, 0);
          path.lineTo(14.167, 0);
          path.cubicTo(14.388, 0, 14.6, 0.088, 14.756, 0.244);
          path.cubicTo(14.912, 0.4, 15, 0.612, 15, 0.833);
          path.lineTo(15, 10);
          path.lineTo(0, 10);
          path.lineTo(0, 0.833);
          path.cubicTo(0, 0.612, 0.088, 0.4, 0.244, 0.244);
          path.cubicTo(0.4, 0.088, 0.612, 0, 0.833, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ddac692':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.221, 2.886);
        {
          final path = Path();
          path.moveTo(7.779, 3.781);
          path.lineTo(7.779, 7.947);
          path.moveTo(7.779, 10.447);
          path.lineTo(7.787, 10.447);
          path.moveTo(6.12, 0.447);
          path.lineTo(0.112, 12.114);
          path.cubicTo(0.037, 12.243, -0.001, 12.389, 0, 12.538);
          path.cubicTo(0.001, 12.687, 0.042, 12.832, 0.119, 12.96);
          path.cubicTo(0.195, 13.087, 0.305, 13.192, 0.435, 13.263);
          path.cubicTo(0.566, 13.334, 0.713, 13.369, 0.862, 13.364);
          path.lineTo(14.695, 13.364);
          path.cubicTo(14.844, 13.369, 14.991, 13.334, 15.122, 13.263);
          path.cubicTo(15.253, 13.192, 15.362, 13.087, 15.438, 12.96);
          path.cubicTo(15.515, 12.832, 15.556, 12.687, 15.557, 12.538);
          path.cubicTo(15.558, 12.389, 15.52, 12.243, 15.445, 12.114);
          path.lineTo(9.445, 0.447);
          path.cubicTo(9.354, 0.31, 9.23, 0.197, 9.085, 0.119);
          path.cubicTo(8.939, 0.041, 8.777, 0, 8.612, 0);
          path.cubicTo(8.447, 0, 8.284, 0.041, 8.139, 0.119);
          path.cubicTo(7.994, 0.197, 7.87, 0.31, 7.779, 0.447);
          path.lineTo(6.12, 0.447);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'e0b535c0':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3.75, 4.5);
        {
          final path = Path();
          path.moveTo(0, 4.5);
          path.lineTo(3, 7.5);
          path.lineTo(10.5, 0);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'e0fe15ed':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.917, 1.667);
        {
          final path = Path();
          path.moveTo(12.083, 12.5);
          path.lineTo(13, 14.917);
          path.lineTo(15.417, 15.833);
          path.lineTo(13, 16.75);
          path.moveTo(2.083, 0);
          path.lineTo(2.083, 4.167);
          path.moveTo(0, 2.083);
          path.lineTo(4.167, 2.083);
          path.moveTo(7.083, 0);
          path.lineTo(8.833, 5);
          path.lineTo(13.75, 6.667);
          path.lineTo(8.833, 8.333);
          path.lineTo(7.083, 13.333);
          path.lineTo(5.333, 8.333);
          path.lineTo(0.417, 6.667);
          path.lineTo(5.333, 5);
          path.lineTo(7.083, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'e3e3ed35':
        canvas.scale(size.width / 23, size.height / 23);
        canvas.save();
        canvas.translate(4.792, 4.792);
        {
          final path = Path();
          path.moveTo(6.708, 0);
          path.lineTo(6.708, 13.417);
          path.moveTo(0, 6.708);
          path.lineTo(13.417, 6.708);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.581
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'e7ce778c':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(2.25, 2.25);
        {
          final path = Path();
          path.moveTo(6.75, 4.5);
          path.cubicTo(6.153, 4.5, 5.581, 4.737, 5.159, 5.159);
          path.cubicTo(4.737, 5.581, 4.5, 6.153, 4.5, 6.75);
          path.cubicTo(4.5, 7.347, 4.737, 7.919, 5.159, 8.341);
          path.cubicTo(5.581, 8.763, 6.153, 9, 6.75, 9);
          path.cubicTo(7.347, 9, 7.919, 8.763, 8.341, 8.341);
          path.cubicTo(8.763, 7.919, 9, 7.347, 9, 6.75);
          path.cubicTo(9, 6.153, 8.763, 5.581, 8.341, 5.159);
          path.cubicTo(7.919, 4.737, 7.347, 4.5, 6.75, 4.5);
          path.close();
          path.moveTo(6.75, 0);
          path.cubicTo(5.864, 0, 4.986, 0.175, 4.167, 0.514);
          path.cubicTo(3.348, 0.853, 2.604, 1.35, 1.977, 1.977);
          path.cubicTo(1.35, 2.604, 0.853, 3.348, 0.514, 4.167);
          path.cubicTo(0.175, 4.986, 0, 5.864, 0, 6.75);
          path.cubicTo(0, 7.636, 0.175, 8.514, 0.514, 9.333);
          path.cubicTo(0.853, 10.152, 1.35, 10.896, 1.977, 11.523);
          path.cubicTo(2.604, 12.15, 3.348, 12.647, 4.167, 12.986);
          path.cubicTo(4.986, 13.325, 5.864, 13.5, 6.75, 13.5);
          path.cubicTo(8.54, 13.5, 10.257, 12.789, 11.523, 11.523);
          path.cubicTo(12.789, 10.257, 13.5, 8.54, 13.5, 6.75);
          path.cubicTo(13.5, 4.96, 12.789, 3.243, 11.523, 1.977);
          path.cubicTo(10.257, 0.711, 8.54, 0, 6.75, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'e9a00dc7':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(4.167, 2.5);
        {
          final path = Path();
          path.moveTo(7.5, 0);
          path.lineTo(1.667, 0);
          path.cubicTo(1.225, 0, 0.801, 0.176, 0.488, 0.488);
          path.cubicTo(0.176, 0.801, 0, 1.225, 0, 1.667);
          path.lineTo(0, 15);
          path.lineTo(11.667, 15);
          path.lineTo(11.667, 4.167);
          path.lineTo(7.5, 0);
          path.close();
          path.moveTo(7.5, 0);
          path.lineTo(7.5, 5);
          path.lineTo(11.667, 5);
          path.moveTo(2.5, 8.333);
          path.lineTo(9.167, 8.333);
          path.moveTo(2.5, 11.667);
          path.lineTo(7.5, 11.667);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'eb273da0':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(3, 3);
        {
          final path = Path();
          path.moveTo(12, 12);
          path.lineTo(8.775, 8.775);
          path.moveTo(10.5, 5.25);
          path.cubicTo(10.5, 5.939, 10.364, 6.622, 10.1, 7.259);
          path.cubicTo(9.837, 7.896, 9.45, 8.475, 8.962, 8.962);
          path.cubicTo(8.475, 9.45, 7.896, 9.837, 7.259, 10.1);
          path.cubicTo(6.622, 10.364, 5.939, 10.5, 5.25, 10.5);
          path.cubicTo(4.561, 10.5, 3.878, 10.364, 3.241, 10.1);
          path.cubicTo(2.604, 9.837, 2.025, 9.45, 1.538, 8.962);
          path.cubicTo(1.05, 8.475, 0.663, 7.896, 0.4, 7.259);
          path.cubicTo(0.136, 6.622, 0, 5.939, 0, 5.25);
          path.cubicTo(0, 3.858, 0.553, 2.522, 1.538, 1.538);
          path.cubicTo(2.522, 0.553, 3.858, 0, 5.25, 0);
          path.cubicTo(6.642, 0, 7.978, 0.553, 8.962, 1.538);
          path.cubicTo(9.947, 2.522, 10.5, 3.858, 10.5, 5.25);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ebb95349':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.5, 3.333);
        {
          final path = Path();
          path.moveTo(0, 1.667);
          path.lineTo(4.167, 5);
          path.lineTo(7.5, 0);
          path.lineTo(10.833, 5);
          path.lineTo(15, 1.667);
          path.lineTo(13.333, 11.667);
          path.lineTo(1.667, 11.667);
          path.lineTo(0, 1.667);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ecaa46b':
        canvas.scale(size.width / 23, size.height / 23);
        canvas.save();
        canvas.translate(5.75, 5.75);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(11.5, 11.5);
          path.moveTo(11.5, 0);
          path.lineTo(0, 11.5);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.581
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'f291dadf':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.5);
        {
          final path = Path();
          path.moveTo(6.667, 10);
          path.lineTo(6.667, 0);
          path.moveTo(6.667, 0);
          path.lineTo(3.333, 3.333);
          path.moveTo(6.667, 0);
          path.lineTo(10, 3.333);
          path.moveTo(0, 5.833);
          path.lineTo(0, 12.5);
          path.cubicTo(0, 12.942, 0.176, 13.366, 0.488, 13.679);
          path.cubicTo(0.801, 13.991, 1.225, 14.167, 1.667, 14.167);
          path.lineTo(11.667, 14.167);
          path.cubicTo(12.109, 14.167, 12.533, 13.991, 12.845, 13.679);
          path.cubicTo(13.158, 13.366, 13.333, 12.942, 13.333, 12.5);
          path.lineTo(13.333, 5.833);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'f293e5e1':
        canvas.scale(size.width / 17, size.height / 17);
        canvas.save();
        canvas.translate(2.021, 1.063);
        {
          final path = Path();
          path.moveTo(2.937, 7.437);
          path.lineTo(2.937, 2.479);
          path.cubicTo(2.937, 2.197, 3.049, 1.927, 3.248, 1.728);
          path.cubicTo(3.448, 1.529, 3.718, 1.417, 4, 1.417);
          path.cubicTo(4.281, 1.417, 4.552, 1.529, 4.751, 1.728);
          path.cubicTo(4.95, 1.927, 5.062, 2.197, 5.062, 2.479);
          path.lineTo(5.062, 6.729);
          path.lineTo(5.062, 1.062);
          path.cubicTo(5.062, 0.781, 5.174, 0.51, 5.373, 0.311);
          path.cubicTo(5.573, 0.112, 5.843, 0, 6.125, 0);
          path.cubicTo(6.406, 0, 6.677, 0.112, 6.876, 0.311);
          path.cubicTo(7.075, 0.51, 7.187, 0.781, 7.187, 1.062);
          path.lineTo(7.187, 6.729);
          path.lineTo(7.187, 1.771);
          path.cubicTo(7.187, 1.489, 7.299, 1.219, 7.498, 1.02);
          path.cubicTo(7.698, 0.82, 7.968, 0.708, 8.25, 0.708);
          path.cubicTo(8.531, 0.708, 8.802, 0.82, 9.001, 1.02);
          path.cubicTo(9.2, 1.219, 9.312, 1.489, 9.312, 1.771);
          path.lineTo(9.312, 7.437);
          path.lineTo(9.312, 3.896);
          path.cubicTo(9.312, 3.614, 9.424, 3.344, 9.623, 3.145);
          path.cubicTo(9.823, 2.945, 10.093, 2.833, 10.375, 2.833);
          path.cubicTo(10.656, 2.833, 10.927, 2.945, 11.126, 3.145);
          path.cubicTo(11.325, 3.344, 11.437, 3.614, 11.437, 3.896);
          path.lineTo(11.437, 9.562);
          path.cubicTo(11.437, 10.878, 10.915, 12.139, 9.985, 13.069);
          path.cubicTo(9.055, 13.998, 7.794, 14.521, 6.479, 14.521);
          path.lineTo(5.77, 14.521);
          path.cubicTo(5.048, 14.497, 4.344, 14.289, 3.724, 13.917);
          path.cubicTo(3.104, 13.546, 2.59, 13.022, 2.229, 12.396);
          path.lineTo(0.104, 8.854);
          path.cubicTo(0.009, 8.656, -0.022, 8.433, 0.015, 8.217);
          path.cubicTo(0.052, 8, 0.156, 7.8, 0.311, 7.645);
          path.cubicTo(0.467, 7.49, 0.666, 7.386, 0.883, 7.349);
          path.cubicTo(1.099, 7.312, 1.322, 7.343, 1.52, 7.437);
          path.lineTo(2.937, 8.854);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.275
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'f444c0e8':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(4.5, 2.25);
        {
          final path = Path();
          path.moveTo(0, 6);
          path.lineTo(0, 6.75);
          path.cubicTo(0, 7.943, 0.474, 9.088, 1.318, 9.932);
          path.cubicTo(2.162, 10.776, 3.307, 11.25, 4.5, 11.25);
          path.moveTo(4.5, 11.25);
          path.cubicTo(5.693, 11.25, 6.838, 10.776, 7.682, 9.932);
          path.cubicTo(8.526, 9.088, 9, 7.943, 9, 6.75);
          path.lineTo(9, 6);
          path.moveTo(4.5, 11.25);
          path.lineTo(4.5, 13.5);
          path.moveTo(2.25, 13.5);
          path.lineTo(6.75, 13.5);
          path.moveTo(4.5, 0);
          path.cubicTo(3.903, 0, 3.331, 0.237, 2.909, 0.659);
          path.cubicTo(2.487, 1.081, 2.25, 1.653, 2.25, 2.25);
          path.lineTo(2.25, 6.75);
          path.cubicTo(2.25, 7.347, 2.487, 7.919, 2.909, 8.341);
          path.cubicTo(3.331, 8.763, 3.903, 9, 4.5, 9);
          path.cubicTo(5.097, 9, 5.669, 8.763, 6.091, 8.341);
          path.cubicTo(6.513, 7.919, 6.75, 7.347, 6.75, 6.75);
          path.lineTo(6.75, 2.25);
          path.cubicTo(6.75, 1.653, 6.513, 1.081, 6.091, 0.659);
          path.cubicTo(5.669, 0.237, 5.097, 0, 4.5, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'f79b8a6a':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.508, 2.5);
        {
          final path = Path();
          path.moveTo(4.158, 9.167);
          path.cubicTo(4.474, 9.779, 4.952, 10.292, 5.54, 10.651);
          path.cubicTo(6.128, 11.009, 6.803, 11.199, 7.492, 11.199);
          path.cubicTo(8.18, 11.199, 8.856, 11.009, 9.444, 10.651);
          path.cubicTo(10.032, 10.292, 10.51, 9.779, 10.825, 9.167);
          path.moveTo(4.992, 5);
          path.lineTo(5, 5);
          path.moveTo(9.992, 5);
          path.lineTo(10, 5);
          path.moveTo(15, 7.5);
          path.cubicTo(15, 8.485, 14.806, 9.46, 14.429, 10.37);
          path.cubicTo(14.052, 11.28, 13.5, 12.107, 12.803, 12.803);
          path.cubicTo(12.107, 13.5, 11.28, 14.052, 10.37, 14.429);
          path.cubicTo(9.46, 14.806, 8.485, 15, 7.5, 15);
          path.cubicTo(6.515, 15, 5.54, 14.806, 4.63, 14.429);
          path.cubicTo(3.72, 14.052, 2.893, 13.5, 2.197, 12.803);
          path.cubicTo(1.5, 12.107, 0.948, 11.28, 0.571, 10.37);
          path.cubicTo(0.194, 9.46, 0, 8.485, 0, 7.5);
          path.cubicTo(0, 5.511, 0.79, 3.603, 2.197, 2.197);
          path.cubicTo(3.603, 0.79, 5.511, 0, 7.5, 0);
          path.cubicTo(9.489, 0, 11.397, 0.79, 12.803, 2.197);
          path.cubicTo(14.21, 3.603, 15, 5.511, 15, 7.5);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'f92851e4':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 2.5);
        {
          final path = Path();
          path.moveTo(6.667, 10);
          path.lineTo(6.667, 0);
          path.moveTo(6.667, 0);
          path.lineTo(3.333, 3.333);
          path.moveTo(6.667, 0);
          path.lineTo(10, 3.333);
          path.moveTo(0, 5.833);
          path.lineTo(0, 12.5);
          path.cubicTo(0, 12.942, 0.176, 13.366, 0.488, 13.679);
          path.cubicTo(0.801, 13.991, 1.225, 14.167, 1.667, 14.167);
          path.lineTo(11.667, 14.167);
          path.cubicTo(12.109, 14.167, 12.533, 13.991, 12.845, 13.679);
          path.cubicTo(13.158, 13.366, 13.333, 12.942, 13.333, 12.5);
          path.lineTo(13.333, 5.833);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'fa12d9bd':
        canvas.scale(size.width / 19, size.height / 19);
        canvas.save();
        canvas.translate(7.125, 1.583);
        {
          final path = Path();
          path.moveTo(2.375, 0);
          path.cubicTo(3.687, 0, 4.75, 1.063, 4.75, 2.375);
          path.lineTo(4.75, 7.125);
          path.cubicTo(4.75, 8.437, 3.687, 9.5, 2.375, 9.5);
          path.cubicTo(1.063, 9.5, 0, 8.437, 0, 7.125);
          path.lineTo(0, 2.375);
          path.cubicTo(0, 1.063, 1.063, 0, 2.375, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        canvas.save();
        canvas.translate(3.958, 7.917);
        {
          final path = Path();
          path.moveTo(0, 0);
          path.lineTo(0, 1.583);
          path.cubicTo(0, 3.053, 0.584, 4.463, 1.623, 5.502);
          path.cubicTo(2.662, 6.541, 4.072, 7.125, 5.542, 7.125);
          path.moveTo(5.542, 7.125);
          path.cubicTo(7.011, 7.125, 8.421, 6.541, 9.46, 5.502);
          path.cubicTo(10.499, 4.463, 11.083, 3.053, 11.083, 1.583);
          path.lineTo(11.083, 0);
          path.moveTo(5.542, 7.125);
          path.lineTo(5.542, 9.5);
          path.moveTo(3.167, 9.5);
          path.lineTo(7.917, 9.5);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.425
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'fc02592d':
        canvas.scale(size.width / 18, size.height / 18);
        canvas.save();
        canvas.translate(1.5, 3);
        {
          final path = Path();
          path.moveTo(9.75, 12);
          path.lineTo(9.75, 10.5);
          path.cubicTo(9.75, 9.704, 9.434, 8.941, 8.871, 8.379);
          path.cubicTo(8.309, 7.816, 7.546, 7.5, 6.75, 7.5);
          path.lineTo(3, 7.5);
          path.cubicTo(2.204, 7.5, 1.441, 7.816, 0.879, 8.379);
          path.cubicTo(0.316, 8.941, 0, 9.704, 0, 10.5);
          path.lineTo(0, 12);
          path.moveTo(15, 12);
          path.lineTo(15, 10.5);
          path.cubicTo(15.005, 9.831, 14.786, 9.181, 14.378, 8.651);
          path.cubicTo(13.97, 8.121, 13.397, 7.742, 12.75, 7.575);
          path.moveTo(9.75, 0.15);
          path.cubicTo(10.35, 0.347, 10.873, 0.729, 11.243, 1.241);
          path.cubicTo(11.614, 1.753, 11.813, 2.368, 11.813, 3);
          path.cubicTo(11.813, 3.632, 11.614, 4.247, 11.243, 4.759);
          path.cubicTo(10.873, 5.271, 10.35, 5.653, 9.75, 5.85);
          path.moveTo(7.5, 3);
          path.cubicTo(7.5, 3.796, 7.184, 4.559, 6.621, 5.121);
          path.cubicTo(6.059, 5.684, 5.296, 6, 4.5, 6);
          path.cubicTo(3.704, 6, 2.941, 5.684, 2.379, 5.121);
          path.cubicTo(1.816, 4.559, 1.5, 3.796, 1.5, 3);
          path.cubicTo(1.5, 2.204, 1.816, 1.441, 2.379, 0.879);
          path.cubicTo(2.941, 0.316, 3.704, 0, 4.5, 0);
          path.cubicTo(5.296, 0, 6.059, 0.316, 6.621, 0.879);
          path.cubicTo(7.184, 1.441, 7.5, 2.204, 7.5, 3);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.237
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'fc32b492':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(2.917, 1.667);
        {
          final path = Path();
          path.moveTo(12.083, 12.5);
          path.lineTo(13, 14.917);
          path.lineTo(15.417, 15.833);
          path.lineTo(13, 16.75);
          path.moveTo(2.083, 0);
          path.lineTo(2.083, 4.167);
          path.moveTo(0, 2.083);
          path.lineTo(4.167, 2.083);
          path.moveTo(7.083, 0);
          path.lineTo(8.833, 5);
          path.lineTo(13.75, 6.667);
          path.lineTo(8.833, 8.333);
          path.lineTo(7.083, 13.333);
          path.lineTo(5.333, 8.333);
          path.lineTo(0.417, 6.667);
          path.lineTo(5.333, 5);
          path.lineTo(7.083, 0);
          path.close();
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
      case 'ff706522':
        canvas.scale(size.width / 20, size.height / 20);
        canvas.save();
        canvas.translate(3.333, 5.833);
        {
          final path = Path();
          path.moveTo(4.167, 0);
          path.lineTo(0, 4.167);
          path.moveTo(0, 4.167);
          path.lineTo(4.167, 8.333);
          path.moveTo(0, 4.167);
          path.lineTo(9.167, 4.167);
          path.cubicTo(10.272, 4.167, 11.332, 4.606, 12.113, 5.387);
          path.cubicTo(12.894, 6.168, 13.333, 7.228, 13.333, 8.333);
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.375
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FigmaVectorPainter oldDelegate) =>
      keyId != oldDelegate.keyId || color != oldDelegate.color;
}
