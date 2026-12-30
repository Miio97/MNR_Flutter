import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../controller/mock_meeting_controller.dart';
import 'meeting_widgets.dart';
import '../../model/participant.dart';

class VideoTile extends StatelessWidget {
  const VideoTile(
    this.person, {
    super.key,
    required this.photo,
    required this.onTap,
    required this.active,
    this.small = false,
    this.radius = 20,
    this.caption,
    this.effect = 0,
    this.strength = 0,
    this.background = 0,
    this.liveVideo,
  });
  final Participant person;
  final int? photo;
  final VoidCallback? onTap;
  final bool active, small;
  final double radius, strength;
  final int effect, background;
  final String? caption;
  final Widget? liveVideo;
  @override
  Widget build(BuildContext context) {
    final media = person.mediaState;
    final name = person.displayName;
    final hasMockPhotoVideo = media.cameraRequested && photo != null;
    return Semantics(
      label:
          '$name, mic ${media.micRequested ? "bật" : "tắt"}, camera ${media.cameraRequested ? "bật" : "tắt"}',
      button: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(radius),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: active ? const Color(0xff10b981) : const Color(0x24142c31),
              width: active ? 2 : 1,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (liveVideo != null)
                liveVideo!
              else if (hasMockPhotoVideo) ...[
                if (background == 1)
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Image.asset(
                      portrait(photo!),
                      fit: BoxFit.cover,
                      cacheWidth: 420,
                    ),
                  ),
                if (background >= 2)
                  Image.asset(backdrops[background - 2], fit: BoxFit.cover),
                Align(
                  child: FractionallySizedBox(
                    widthFactor: background != 0 ? 0.66 : 1,
                    heightFactor: 1,
                    child: Image.asset(
                      portrait(photo!),
                      fit: BoxFit.cover,
                      cacheWidth: small ? 420 : 960,
                      gaplessPlayback: true,
                      color: effect == 0
                          ? null
                          : (effect == 1 ? Colors.white : Colors.black)
                                .withValues(alpha: strength / 450),
                      colorBlendMode: BlendMode.srcATop,
                    ),
                  ),
                ),
              ] else
                Center(
                  child: FractionallySizedBox(
                    heightFactor: .55,
                    widthFactor: .55,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: avatar(photo, name, size: 92),
                    ),
                  ),
                ),
              const Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: 44,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 7,
                left: small ? 5 : 8,
                right: 6,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: small ? 5 : 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xc7090f13),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        if (!small)
                          glyph(
                            media.micRequested ? '2a8cb3b9' : '9fe3867d',
                            12,
                            media.micRequested ? videoMint : surface,
                          ),
                        Flexible(
                          child: Text(
                            caption ?? shortName(name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(small ? 10 : 11, surface),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const backdrops = [
  'assets/images/meeting/art4686.png',
  'assets/images/meeting/art4696.png',
  'assets/images/meeting/art4704.png',
];
