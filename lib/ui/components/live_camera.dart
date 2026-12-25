import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../controller/media_controller.dart';
import '../theme/app_colors.dart';

class LiveCamera extends StatelessWidget {
  const LiveCamera(this.media, {super.key});
  final MediaController media;
  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) => Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(
                color: AppColors.ink,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (media.camera.view case final view?)
                      RTCVideoView(
                        view,
                        mirror: media.camera.isFrontCamera,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      ),
                    if (!media.enabled && !media.joined)
                      Center(
                        child: Icon(
                          Icons.videocam_off_outlined,
                          color: Colors.white54,
                          size: 44,
                        ),
                      ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 10,
                          ),
                          child: Text(
                            media.joined
                                ? (media.published
                                      ? 'Đã gửi video'
                                      : 'Trong phòng')
                                : 'Chỉ bạn nhìn thấy',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (media.error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                media.error!,
                style: TextStyle(color: tokens.textPrimary),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: media.enabled || media.starting
                    ? () => media.stop()
                    : media.canStart
                    ? media.start
                    : null,
                icon: Icon(
                  media.enabled
                      ? Icons.videocam_off_outlined
                      : Icons.videocam_outlined,
                ),
                label: Text(
                  media.starting
                      ? 'Hủy mở camera'
                      : media.enabled
                      ? 'Tắt camera'
                      : 'Bật camera',
                ),
              ),
              IconButton(
                tooltip: 'Đổi camera',
                onPressed: media.enabled ? media.flip : null,
                icon: const Icon(Icons.cameraswitch_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
