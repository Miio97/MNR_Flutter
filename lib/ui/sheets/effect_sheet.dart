part of 'meeting_sheet.dart';

Future<void> showCameraEffects(
  BuildContext context,
  MediaController media,
) async {
  media.effects.discard();
  media.effects.activate();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: FractionallySizedBox(
        heightFactor: .88,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ListenableBuilder(
            listenable: media,
            builder: (context, _) {
              final view = media.camera.view;
              final preview = ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(
                  color: const Color(0xff132926),
                  child: view != null && media.cameraEnabled
                      ? RTCVideoView(
                          view,
                          mirror: media.camera.isFrontCamera,
                          objectFit: RTCVideoViewObjectFit
                              .RTCVideoViewObjectFitContain,
                        )
                      : const Center(
                          child: Text(
                            'Camera đang tắt',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                ),
              );
              final controls = SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    EffectPicker(
                      media.effects,
                      allowed: media.allowed,
                      inMeeting: true,
                    ),
                    if (Theme.of(context).platform == TargetPlatform.android)
                      ExpansionTile(
                        leading: const Icon(Icons.tune),
                        title: const Text('Ánh sáng và làm đẹp'),
                        subtitle: const Text('Áp dụng ngay trong phiên này'),
                        children: [
                          Text('Độ sáng · ${media.brightness}'),
                          Slider(
                            value: media.brightness.toDouble(),
                            min: -25,
                            max: 25,
                            divisions: 50,
                            onChanged: (v) =>
                                media.tuneCamera(brightness: v.round()),
                          ),
                          Text('Làm mịn da · ${media.smooth}'),
                          Slider(
                            value: media.smooth.toDouble(),
                            min: 0,
                            max: 60,
                            divisions: 30,
                            onChanged: (v) =>
                                media.tuneCamera(smooth: v.round()),
                          ),
                          TextButton(
                            onPressed: () =>
                                media.tuneCamera(brightness: 0, smooth: 0),
                            child: const Text('Đặt lại'),
                          ),
                        ],
                      ),
                  ],
                ),
              );
              return LayoutBuilder(
                builder: (context, bounds) {
                  final wide =
                      bounds.maxWidth >= 520 &&
                      bounds.maxWidth > bounds.maxHeight;
                  return Column(
                    children: [
                      if (bounds.maxHeight > 115)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Camera và hiệu ứng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng',
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      Expanded(
                        child: Flex(
                          direction: wide ? Axis.horizontal : Axis.vertical,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            if (bounds.maxHeight > 300 || wide)
                              SizedBox(
                                width: wide ? bounds.maxWidth * .36 : null,
                                height: wide
                                    ? null
                                    : media.cameraEnabled
                                    ? (bounds.maxHeight * .28).clamp(86, 190)
                                    : 50,
                                child: preview,
                              ),
                            Expanded(child: controls),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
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
                () => s.update(() => s.effect = effect = i),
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
                  onChanged: (v) => s.update(() => s.intensity = intensity = v),
                ),
              ],
            ),
          ),
        ],
        null,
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
                        : s.update(() => s.background = background = id),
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
      null,
    );
  }
}
