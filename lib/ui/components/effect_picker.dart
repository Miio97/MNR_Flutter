import 'package:material_ui/material_ui.dart';

import '../../controller/effect_controller.dart';
import '../../model/effect.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';

class EffectPicker extends StatelessWidget {
  const EffectPicker(
    this.effects, {
    super.key,
    this.allowed = true,
    this.inMeeting = false,
  });
  final EffectController effects;
  final bool allowed;
  final bool inMeeting;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final c = effects;
    void change(VoidCallback edit) {
      edit();
      if (inMeeting) c.applyInMeeting();
    }

    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final selected = c.draft[c.kind];
        final restricted = !allowed && c.kind == EffectKind.sticker;
        final busy = c.saving || c.restoring;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final k in EffectKind.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Material(
                        color: c.kind == k
                            ? colors.primary
                            : colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => c.changeKind(k),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 3,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                k.label,
                                style: AppTextStyles.chip.copyWith(
                                  color: c.kind == k
                                      ? colors.surface
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey(c.kind),
              initialValue: c.search,
              maxLength: 45,
              onChanged: c.find,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Tìm ${c.kind.label.toLowerCase()}',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (restricted)
              const Text('Chủ phòng chưa cho phép dùng nhãn dán.'),
            if (c.loading || c.restoring) const LinearProgressIndicator(),
            if (c.error != null || c.choiceError != null || c.failed.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.error ?? c.choiceError ?? 'Có ảnh chưa tải được.',
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (!c.connected()) await c.session?.connectSignal();
                      if (!context.mounted) return;
                      c.activate();
                      if (!c.loading) await c.fetch();
                    },
                    child: const Text('Thử lại'),
                  ),
                ],
              )
            else if (!c.loading && c.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  c.search.isEmpty
                      ? 'Chưa có hiệu ứng trong danh mục này.'
                      : 'Không tìm thấy hiệu ứng.',
                ),
              ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisExtent: 94,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: c.items.length + 1,
              itemBuilder: (context, index) {
                final item = index == 0 ? null : c.items[index - 1];
                final image = c.images[item?.hash];
                final chosen = selected?.id == item?.id;
                final canPick =
                    !busy &&
                    (item == null ||
                        (!restricted && (!item.hasImage || image != null)));
                return Semantics(
                  selected: chosen,
                  child: Material(
                    color: chosen ? colors.mintSoft : colors.surfaceMuted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: chosen ? colors.primary : colors.border,
                        width: chosen ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: canPick
                          ? () => change(() => c.choose(item))
                          : null,
                      child: Column(
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (image != null)
                                  Image.memory(
                                    image.data,
                                    cacheWidth: 216,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.broken_image_outlined),
                                  )
                                else
                                  Icon(
                                    item == null
                                        ? Icons.block
                                        : c.failed.contains(item.id)
                                        ? Icons.broken_image_outlined
                                        : switch (c.kind) {
                                            EffectKind.filter =>
                                              Icons.filter_vintage_outlined,
                                            EffectKind.background =>
                                              Icons.landscape_outlined,
                                            EffectKind.sticker =>
                                              Icons.face_retouching_natural,
                                          },
                                    color: canPick
                                        ? colors.primary
                                        : colors.textSecondary,
                                    size: 30,
                                  ),
                                if (chosen)
                                  Positioned(
                                    right: 5,
                                    top: 5,
                                    child: Icon(
                                      Icons.check_circle,
                                      color: colors.primary,
                                      size: 18,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                            child: Text(
                              item?.name ?? 'Không dùng',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.cardSubtitle.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            if (c.more)
              TextButton(
                onPressed: c.loading ? null : () => c.fetch(append: true),
                child: const Text('Xem thêm'),
              ),
            if (selected != null && c.kind == EffectKind.filter)
              Row(
                children: [
                  Text('Cường độ ${c.amount}%'),
                  Expanded(
                    child: Slider(
                      value: c.amount.toDouble(),
                      max: 100,
                      onChanged: busy
                          ? null
                          : (v) => change(() => c.setAmount(v.round())),
                    ),
                  ),
                ],
              ),
            if (c.kind == EffectKind.sticker && selected != null && !restricted)
              Text(
                c.automatic
                    ? 'Giữ khuôn mặt trong khung và thực hiện cử chỉ đã chọn.'
                    : 'Nhãn dán hiện khi camera nhận diện được khuôn mặt.',
                style: AppTextStyles.cardSubtitle.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            if (c.kind == EffectKind.sticker &&
                selected != null &&
                (selected.options['trigger'] ?? '') != '')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kích hoạt bằng cử chỉ'),
                subtitle: Text(selected.options['trigger'].toString()),
                value: c.automatic,
                onChanged: restricted || busy
                    ? null
                    : (v) => change(() => c.toggleAuto(v)),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                if (!inMeeting && c.dirty)
                  TextButton(
                    onPressed: busy ? null : c.discard,
                    child: const Text('Hoàn tác'),
                  ),
                TextButton(
                  onPressed: busy ? null : () => change(c.reset),
                  child: Text(inMeeting ? 'Gỡ tất cả hiệu ứng' : 'Đặt lại'),
                ),
              ],
            ),
            if (inMeeting && c.saveError != null) Text(c.saveError!),
            if (!inMeeting)
              AppButton(
                label: 'Áp dụng',
                loading: c.saving,
                onPressed: busy || !c.dirty
                    ? null
                    : () async {
                        if (await c.apply() && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Đã lưu hiệu ứng camera.'),
                            ),
                          );
                        }
                      },
              ),
          ],
        );
      },
    );
  }
}
