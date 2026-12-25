import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'auth_action.dart';

String accountError(String code) => switch (code) {
  'WRONG_PASSWORD' => 'Mật khẩu hiện tại chưa đúng.',
  'OTP_REQUIRED' => 'Hãy xác minh email trước khi đổi mật khẩu.',
  'EMAIL_TAKEN' => 'Email này đã được dùng cho tài khoản khác.',
  'INVALID_AVATAR' => 'Hãy chọn ảnh JPEG hoặc PNG hợp lệ.',
  'AVATAR_TOO_LARGE' ||
  'HTTP_413' => 'Ảnh quá lớn. Hãy chọn ảnh tối đa 5 MB và 32 triệu điểm ảnh.',
  _ => AuthError.messageFor(code),
};

void accountMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmAccountAction(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<T?> accountSheet<T>(
  BuildContext context,
  String title,
  WidgetBuilder content,
) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 540),
  builder: (sheet) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Text(title, style: Theme.of(sheet).textTheme.titleLarge),
          ),
          content(sheet),
        ],
      ),
    ),
  ),
);

class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.border),
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
      ),
      child: Column(
        children: [
          for (final (index, item) in children.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: colors.border,
              ),
            item,
          ],
        ],
      ),
    );
  }
}

class AccountTile extends StatelessWidget {
  const AccountTile({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.onTap,
    this.trailing,
    this.selected = false,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ListTile(
      title: Text(
        title,
        style: AppTextStyles.cardTitle.copyWith(color: colors.textPrimary),
      ),
      subtitle: detail == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                detail!,
                style: AppTextStyles.cardSubtitle.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      horizontalTitleGap: 12,
      minVerticalPadding: 10,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.mintSoft,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, size: 21, color: colors.primary),
      ),
      trailing:
          trailing ??
          (selected
              ? Icon(Icons.check_circle_rounded, color: colors.primary)
              : Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textSecondary,
                  size: 21,
                )),
      onTap: onTap,
    );
  }
}
