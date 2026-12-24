import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Hộp thoại hướng dẫn mở Cài đặt ứng dụng khi quyền Camera hoặc Micro bị từ chối vĩnh viễn.
Future<void> showPermissionSettingsDialog(
  BuildContext context, {
  required String deviceName,
  required Future<bool> Function() onOpenSettings,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final tokens = AppColors.of(dialogContext);
      return AlertDialog(
        title: Text('Cần cấp quyền $deviceName'),
        content: Text(
          'Quyền truy cập $deviceName đang bị chặn trong cài đặt thiết bị. '
          'Hãy mở Cài đặt ứng dụng để cho phép nếu bạn muốn bật $deviceName.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await onOpenSettings();
            },
            style: FilledButton.styleFrom(backgroundColor: tokens.primaryDark),
            child: const Text('Mở cài đặt'),
          ),
        ],
      );
    },
  );
}
