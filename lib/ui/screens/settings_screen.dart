import 'package:material_ui/material_ui.dart';

import '../../controller/account_controller.dart';
import '../../controller/settings_controller.dart';
import '../../main.dart';
import '../../services/session_service.dart';
import '../components/app_button.dart';
import '../components/user_avatar.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Tab Cài đặt: hồ sơ từ `AccountController`, tùy chọn giao diện & đăng xuất qua `SettingsController`.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openThemePicker(BuildContext context, SettingsController settings) {
    final tokens = AppColors.of(context);

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.screenPadding,
              AppDimensions.space12,
              AppDimensions.screenPadding,
              AppDimensions.space20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
                Text(
                  'Chọn giao diện',
                  style: AppTextStyles.sectionTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppDimensions.space12),
                _ThemeModeOptionTile(
                  icon: Icons.light_mode_outlined,
                  title: 'Sáng',
                  subtitle: 'Nền xanh ngọc sáng nhẹ nhàng',
                  selected: settings.themeMode == ThemeMode.light,
                  onTap: () {
                    settings.setThemeMode(ThemeMode.light);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const SizedBox(height: AppDimensions.space8),
                _ThemeModeOptionTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Tối',
                  subtitle: 'Nền xanh rừng trầm dịu mắt ban đêm',
                  selected: settings.themeMode == ThemeMode.dark,
                  onTap: () {
                    settings.setThemeMode(ThemeMode.dark);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const SizedBox(height: AppDimensions.space8),
                _ThemeModeOptionTile(
                  icon: Icons.brightness_auto_outlined,
                  title: 'Theo hệ thống',
                  subtitle: 'Tự động khớp cài đặt thiết bị',
                  selected: settings.themeMode == ThemeMode.system,
                  onTap: () {
                    settings.setThemeMode(ThemeMode.system);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleSwitchAccount(
    BuildContext context,
    SettingsController settings,
  ) async {
    final ok = await settings.switchAccount();
    if (!context.mounted || ok) return;
    final code = settings.lastError?.code ?? 'STORAGE_ERROR';
    _showMessage(context, 'Chưa thể đổi tài khoản (mã: $code)');
  }

  void _openAccountSessionSheet(
    BuildContext context,
    AccountController account,
    SettingsController settings,
    SessionService session,
  ) {
    final tokens = AppColors.of(context);
    final user = account.user;
    if (user == null) {
      _showMessage(context, 'Chưa có phiên đăng nhập');
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.screenPadding,
              AppDimensions.space12,
              AppDimensions.screenPadding,
              AppDimensions.space20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
                Text(
                  'Phiên tài khoản hiện tại',
                  style: AppTextStyles.sectionTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppDimensions.space12),
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space14),
                  decoration: BoxDecoration(
                    color: tokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusMedium,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.displayName,
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space4),
                      Text(
                        '@${user.username}${account.email.isNotEmpty ? " · ${account.email}" : ""}',
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space6),
                      Text(
                        session.remembered
                            ? 'Phiên đã lưu trên thiết bị · Có thể đổi tài khoản để giữ phiên này.'
                            : 'Phiên tạm thời · Đăng xuất sẽ kết thúc phiên trên máy chủ.',
                        style: AppTextStyles.caption.copyWith(
                          color: tokens.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (session.remembered) ...[
                  const SizedBox(height: AppDimensions.space16),
                  AppButton(
                    label: 'Đổi tài khoản',
                    icon: Icons.switch_account_outlined,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _handleSwitchAccount(context, settings);
                    },
                  ),
                ],
                const SizedBox(height: AppDimensions.space10),
                AppButton(
                  label: 'Đăng xuất',
                  secondary: session.remembered,
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _handleLogout(context, settings);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleLogout(
    BuildContext context,
    SettingsController settings,
  ) async {
    final ok = await settings.logout();
    if (!context.mounted) return;
    if (ok) {
      _showMessage(context, 'Đã đăng xuất khỏi phiên hiện tại');
    } else {
      final code = settings.lastError?.code ?? 'LOGOUT_FAILED';
      _showMessage(context, 'Đã xóa phiên cục bộ (mã: $code)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final session = SessionScope.of(context);
    final scope = HomeScope.of(context);
    final merged = Listenable.merge([session, scope.account, scope.settings]);

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: merged,
        builder: (context, _) {
          final account = scope.account;
          final settings = scope.settings;
          final subtitle = account.email.isNotEmpty
              ? account.email
              : account.signedIn
              ? '@${account.user!.username}'
              : 'Chưa đăng nhập';

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.screenPadding,
              AppDimensions.space16,
              AppDimensions.screenPadding,
              AppDimensions.scrollBottomInset,
            ),
            children: [
              Text(
                'CÀI ĐẶT TÀI KHOẢN',
                style: AppTextStyles.overline.copyWith(color: tokens.primary),
              ),
              const SizedBox(height: AppDimensions.space8),
              Text(
                'Cài đặt',
                style: AppTextStyles.pageTitle.copyWith(
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              Text(
                'Cá nhân hóa trải nghiệm MiniMeeting.',
                style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
              ),
              const SizedBox(height: AppDimensions.space16),
              // Thẻ hồ sơ người dùng thật từ AccountController
              Material(
                color: tokens.mintSoft,
                borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
                child: InkWell(
                  onTap: () => _openAccountSessionSheet(
                    context,
                    account,
                    settings,
                    session,
                  ),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
                  child: Padding(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    child: Row(
                      children: [
                        UserAvatar(
                          initials: account.initials,
                          imageBytes: account.avatarBytes,
                          size: AppDimensions.avatarLarge,
                          backgroundColor: tokens.surface,
                          foregroundColor: tokens.primary,
                        ),
                        const SizedBox(width: AppDimensions.space14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                account.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.sectionTitle.copyWith(
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: AppDimensions.space4),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.cardSubtitle.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.primary,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space16),
              // Nhóm cài đặt 1
              _SettingsGroupCard(
                children: [
                  _SettingsRow(
                    icon: Icons.lock_outline_rounded,
                    title: 'Quản lý tài khoản',
                    subtitle: session.remembered
                        ? 'Phiên đã lưu · Đổi tài khoản hoặc bảo mật'
                        : 'Bảo mật và phiên đăng nhập',
                    onTap: () => _openAccountSessionSheet(
                      context,
                      account,
                      settings,
                      session,
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.videocam_outlined,
                    title: 'Âm thanh và hình ảnh',
                    subtitle: 'Microphone và camera',
                    onTap: () => _showMessage(
                      context,
                      'Thiết lập âm thanh & hình ảnh (tính năng đang kết nối)',
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.dark_mode_outlined,
                    title: 'Giao diện',
                    subtitle: settings.themeModeLabel,
                    onTap: () => _openThemePicker(context, settings),
                  ),
                  _SettingsRow(
                    icon: Icons.notifications_none_rounded,
                    title: 'Thông báo',
                    subtitle: 'Lời mời, nhắc lịch và hệ thống',
                    onTap: () => _showMessage(
                      context,
                      'Cài đặt thông báo (tính năng đang kết nối)',
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.language_rounded,
                    title: 'Ngôn ngữ',
                    subtitle: settings.languageLabel,
                    showDivider: false,
                    onTap: () => _showMessage(
                      context,
                      'Ngôn ngữ hiện tại: ${settings.languageLabel}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),
              // Nhóm cài đặt 2
              _SettingsGroupCard(
                children: [
                  _SettingsRow(
                    icon: Icons.info_outline_rounded,
                    title: 'Trợ giúp',
                    subtitle: 'Câu hỏi thường gặp',
                    onTap: () => _showMessage(
                      context,
                      'Trung tâm trợ giúp (tính năng đang kết nối)',
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.info_outline_rounded,
                    title: 'Giới thiệu ứng dụng',
                    subtitle: 'Phiên bản 1.0.0',
                    showDivider: false,
                    onTap: () => _showMessage(
                      context,
                      'Mini Meeting Room Mobile · Phiên bản 1.0.0',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),
              if (session.remembered && account.signedIn)
                Center(
                  child: TextButton.icon(
                    onPressed: settings.loggingOut
                        ? null
                        : () => _handleSwitchAccount(context, settings),
                    icon: const Icon(Icons.switch_account_outlined, size: 19),
                    label: const Text('Đổi tài khoản'),
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 10,
                      ),
                      textStyle: AppTextStyles.button,
                    ),
                  ),
                ),
              Center(
                child: TextButton(
                  onPressed: settings.loggingOut || !account.signedIn
                      ? null
                      : () => _handleLogout(context, settings),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    textStyle: AppTextStyles.button,
                  ),
                  child: Text(
                    settings.loggingOut ? 'Đang đăng xuất...' : 'Đăng xuất',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
        border: Border.all(color: tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showDivider;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.space16,
              vertical: AppDimensions.space12,
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tokens.mintSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: tokens.primary, size: 21),
                ),
                const SizedBox(width: AppDimensions.space14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 74,
            endIndent: AppDimensions.space16,
            color: tokens.border.withValues(alpha: 0.7),
          ),
      ],
    );
  }
}

class _ThemeModeOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeModeOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Material(
      color: selected ? tokens.mintSoft : tokens.surfaceMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        side: BorderSide(color: selected ? tokens.primary : Colors.transparent),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space14),
          child: Row(
            children: [
              Icon(icon, color: tokens.primary, size: 22),
              const SizedBox(width: AppDimensions.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.cardTitle.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTextStyles.cardSubtitle.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  color: tokens.primary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
