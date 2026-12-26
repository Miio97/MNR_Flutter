import 'package:material_ui/material_ui.dart';

import '../../controller/settings_controller.dart';
import '../../services/audio_service.dart';
import '../../services/permission_service.dart';
import '../dialogs/permission_dialog.dart';
import '../theme/app_theme.dart';
import 'account_widgets.dart';

class DeviceSettingsPanel extends StatelessWidget {
  const DeviceSettingsPanel({super.key, required this.settings});

  final SettingsController settings;

  Future<void> _camera(BuildContext context) async {
    final front = await accountSheet<bool>(context, 'Chọn camera', (sheet) {
      return Column(
        children: [
          for (final (value, title, icon) in [
            (true, 'Camera trước', Icons.camera_front_outlined),
            (false, 'Camera sau', Icons.camera_rear_outlined),
          ])
            _Choice(
              icon: icon,
              title: title,
              selected: settings.frontCamera == value,
              onTap: () => Navigator.pop(sheet, value),
            ),
          const _Note('Camera chỉ mở khi bạn bật video.'),
        ],
      );
    });
    if (front != null && context.mounted) await settings.setFrontCamera(front);
  }

  Future<void> _audio(BuildContext context, {required bool input}) async {
    final id = await accountSheet<String>(
      context,
      input ? 'Chọn mic' : 'Chọn loa',
      (_) => _AudioChoices(
        input: input,
        selected: input ? settings.inputId : settings.outputId,
      ),
    );
    if (id == null || !context.mounted) return;
    if (input) {
      await settings.setInputId(id);
    } else {
      await settings.setOutputId(id);
    }
  }

  @override
  Widget build(BuildContext context) => AccountPanel(
    children: [
      AccountTile(
        icon: Icons.videocam_outlined,
        title: 'Camera',
        detail: settings.frontCamera ? 'Camera trước' : 'Camera sau',
        onTap: () => _camera(context),
      ),
      AccountTile(
        icon: Icons.mic_none_rounded,
        title: 'Mic',
        detail: AudioService.inputLabel(settings.inputId),
        onTap: () => _audio(context, input: true),
      ),
      AccountTile(
        icon: Icons.volume_up_outlined,
        title: 'Loa',
        detail: AudioService.outputLabel(settings.outputId),
        onTap: () => _audio(context, input: false),
      ),
    ],
  );
}

class _AudioChoices extends StatefulWidget {
  const _AudioChoices({required this.input, required this.selected});

  final bool input;
  final String selected;

  @override
  State<_AudioChoices> createState() => _AudioChoicesState();
}

class _AudioChoicesState extends State<_AudioChoices> {
  late Future<List<MediaDeviceOption>> _devices = _load();
  bool _asking = false;
  bool _denied = false;

  Future<List<MediaDeviceOption>> _load() =>
      widget.input ? AudioService.loadInputs() : AudioService.loadOutputs();

  Future<void> _choose(String id) async {
    if (_asking) return;
    if (id == 'bluetooth') {
      final permission = PermissionService();
      setState(() => _asking = true);
      final result = await permission.requestBluetoothConnect();
      if (!mounted) return;
      if (result != DevicePermissionResult.granted) {
        setState(() {
          _asking = false;
          _denied = true;
        });
        if (result == DevicePermissionResult.permanentlyDenied) {
          await showPermissionSettingsDialog(
            context,
            deviceName: 'Bluetooth',
            onOpenSettings: permission.openAppSettings,
          );
        }
        return;
      }
    }
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.input;
    final label = input ? AudioService.inputLabel : AudioService.outputLabel;
    return FutureBuilder<List<MediaDeviceOption>>(
      future: _devices,
      builder: (context, snapshot) {
        final available = {
          for (final d in snapshot.data ?? const <MediaDeviceOption>[])
            d.deviceId,
        };
        final ids = input
            ? const ['builtin', 'wired-headset', 'bluetooth']
            : const [
                'auto',
                'speaker',
                'earpiece',
                'wired-headset',
                'bluetooth',
              ];
        final loading = snapshot.connectionState == ConnectionState.waiting;
        String? status(String id) {
          if (id == 'auto') {
            return 'Ưu tiên tai nghe, sau đó đến loa thoại';
          }
          if (id == 'bluetooth' && _denied) {
            return 'Cần cấp quyền Thiết bị ở gần để chọn Bluetooth.';
          }
          if (loading || snapshot.hasError || available.isEmpty) return null;
          if (id == 'builtin') return null;
          if (id == 'wired-headset' || id == 'bluetooth') {
            return available.contains(id) ? 'Đã kết nối' : 'Chưa phát hiện';
          }
          return available.contains(id) ? null : 'Hiện không khả dụng';
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final id in ids)
              _Choice(
                title: label(id),
                detail: status(id),
                icon: switch (id) {
                  'auto' => Icons.auto_mode_rounded,
                  'speaker' => Icons.volume_up_outlined,
                  'earpiece' => Icons.phone_in_talk_outlined,
                  'wired-headset' => Icons.headset_mic_outlined,
                  'bluetooth' => Icons.bluetooth_audio_rounded,
                  _ => Icons.mic_none_rounded,
                },
                selected: id == widget.selected,
                onTap: _asking ? null : () => _choose(id),
              ),
            if (loading) const LinearProgressIndicator(),
            _Note(
              snapshot.hasError || (!loading && available.isEmpty)
                  ? 'Chưa đọc được danh sách thiết bị. Bạn vẫn có thể chọn trước loại thiết bị muốn dùng.'
                  : 'Bạn có thể chọn trước tai nghe. Nếu thiết bị chưa kết nối khi vào phòng, ứng dụng sẽ tự chọn thiết bị khác.',
            ),
            TextButton.icon(
              onPressed: loading || _asking
                  ? null
                  : () {
                      final refreshed = _load();
                      setState(() {
                        _devices = refreshed;
                        _denied = false;
                      });
                    },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Làm mới danh sách'),
            ),
          ],
        );
      },
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      selected: selected,
      selectedTileColor: colors.mintSoft,
      leading: Icon(icon),
      title: Text(title, style: AppTextStyles.cardTitle),
      subtitle: detail == null
          ? null
          : Text(detail!, style: AppTextStyles.cardSubtitle),
      trailing: Icon(
        selected ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: selected ? colors.primary : colors.textSecondary,
        size: 21,
      ),
      onTap: onTap,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
    child: Text(
      text,
      style: AppTextStyles.cardSubtitle.copyWith(
        color: AppColors.of(context).textSecondary,
      ),
    ),
  );
}
