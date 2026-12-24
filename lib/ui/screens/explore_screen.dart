import 'package:material_ui/material_ui.dart';

import '../../controller/effect_controller.dart';
import '../../controller/media_controller.dart';
import '../../main.dart';
import '../components/live_camera.dart';
import '../components/effect_picker.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'video_room_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.active = true});
  final bool active;
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  EffectController? _owned;
  late EffectController effects;
  MediaController? preview;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    effects =
        HomeScope.maybeOf(context)?.effects ??
        (_owned ??= EffectController(SessionScope.of(context)));
    if (widget.active) effects.activate();
  }

  @override
  void didUpdateWidget(ExploreScreen old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    if (widget.active) {
      effects.activate();
    } else {
      preview?.dispose();
      preview = null;
    }
  }

  @override
  void dispose() {
    preview?.dispose();
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.screenPadding,
          16,
          AppDimensions.screenPadding,
          AppDimensions.scrollBottomInset,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'KHÁM PHÁ',
              style: AppTextStyles.overline.copyWith(color: colors.primary),
            ),
            const SizedBox(height: 6),
            Text(
              'Hiệu ứng camera',
              style: AppTextStyles.pageTitle.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            if (preview != null)
              LiveCamera(preview!)
            else
              Material(
                color: colors.mintSoft,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    final camera = MediaController(effects);
                    setState(() => preview = camera);
                    void start() {
                      if (camera.closed || !camera.canStart) return;
                      camera.removeListener(start);
                      camera.start();
                    }

                    camera.addListener(start);
                  },
                  child: SizedBox(
                    height: 162,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.video_camera_front_outlined,
                          size: 40,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Xem trước bằng camera',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        Text(
                          'Chỉ bạn nhìn thấy',
                          style: AppTextStyles.cardSubtitle.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            EffectPicker(effects),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                preview?.dispose();
                setState(() => preview = null);
                openVideoRoom(context, effects);
              },
              icon: const Icon(Icons.video_call_outlined),
              label: const Text('Tham gia phòng video'),
            ),
          ],
        ),
      ),
    );
  }
}
