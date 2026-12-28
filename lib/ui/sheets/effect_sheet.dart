part of 'meeting_sheet.dart';

Future<void> showCameraEffects(
  BuildContext context,
  MediaController media,
) async {
  media.effects.discard();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: FractionallySizedBox(
        heightFactor: .68,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: ListenableBuilder(
            listenable: media,
            builder: (_, _) => EffectPicker(
              media.effects,
              allowed: media.allowed,
              onApplied: () => Navigator.pop(context),
            ),
          ),
        ),
      ),
    ),
  );
  if (!media.closed) media.effects.discard();
}

extension _Effects on _SheetState {
  _Body effects() {
    if (page == Panel.effects) {
      const effects = ['Tự nhiên', 'Ánh sáng mềm', 'Sắc nét'];
      return (
        [
          row(
            'Hình nền ảo',
            '',
            icon: '15511cdd',
            tap: () => go(Panel.background),
          ),
          if (s.can(Panel.stickers))
            row(
              'Nhãn dán',
              '',
              icon: '1984709a',
              tap: () => go(Panel.stickers),
            ),
          Container(
            height: 156,
            clipBehavior: Clip.antiAlias,
            decoration: box().copyWith(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xffd4f3e8), Color(0xffe7f2fc)],
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        label('CAMERA TRƯỚC', size: 11),
                        label(effects[effect], size: 16, bold: true, lines: 2),
                        badge('Bạn · Xem trước'),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Image.asset(
                    portrait(1),
                    height: 156,
                    fit: BoxFit.cover,
                    color: effect == 0
                        ? null
                        : (effect == 1 ? Colors.white : Colors.black)
                              .withValues(alpha: intensity / 450),
                    colorBlendMode: BlendMode.srcATop,
                  ),
                ),
              ],
            ),
          ),
          grid([
            for (int i = 0; i < 3; i++)
              (
                effects[i],
                ['d6fec349', '82c6e64f', '6b22afd9'][i],
                i,
                () => change(() => effect = i),
              ),
          ], selected: effects[effect]),
          Container(
            decoration: box(),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    label('Cường độ'),
                    label('${intensity.round()}%', color: mint),
                  ],
                ),
                Slider(
                  value: intensity,
                  max: 100,
                  onChanged: (v) => change(() => intensity = v),
                ),
              ],
            ),
          ),
        ],
        primaryButton('Áp dụng', () {
          s.update(() {
            s.effect = effect;
            s.intensity = intensity;
          });
          close();
        }, icon: 'd2aa9561'),
      );
    }
    return (
      [
        for (int i = 0; i < 6; i += 2)
          Row(
            spacing: 8,
            children: [
              for (final id in [i, i + 1])
                Expanded(
                  child: InkWell(
                    onTap: () => id == 5
                        ? show('Bản mẫu không truy cập thư viện ảnh.')
                        : change(() => background = id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 76,
                          decoration: box(
                            id == 1 ? const Color(0xffd8e8e6) : surface,
                            13,
                            id == background ? mint : line,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (id >= 2 && id < 5)
                                Image.asset(
                                  backdrops[id - 2],
                                  fit: BoxFit.cover,
                                )
                              else
                                Center(
                                  child: glyph(
                                    id == 0
                                        ? 'ecaa46b'
                                        : id == 1
                                        ? 'bc06cca'
                                        : 'e3e3ed35',
                                  ),
                                ),
                              if (id == background)
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: CircleAvatar(
                                    radius: 12,
                                    backgroundColor: primary,
                                    child: glyph('62fcec86', 14, surface),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        label(
                          [
                            'Không dùng',
                            'Làm mờ nhẹ',
                            'Đồi sương',
                            'Chân trời',
                            'Hoàng hôn',
                            'Thêm ảnh',
                          ][id],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
      primaryButton('Dùng hình nền', () {
        s.update(() => s.background = background);
        close();
      }, icon: 'd2aa9561'),
    );
  }
}
