import 'package:material_ui/material_ui.dart';

import '../../controller/account_controller.dart';
import '../../controller/settings_controller.dart';
import '../../main.dart';
import '../components/account_widgets.dart';
import '../components/device_settings_panel.dart';
import '../components/user_avatar.dart';
import '../theme/app_theme.dart';
import 'account_screen.dart';
import 'account_security_screen.dart';
import 'feedback_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _theme(BuildContext context, SettingsController settings) async {
    final mode = await accountSheet<ThemeMode>(context, 'Chọn giao diện', (
      sheet,
    ) {
      final colors = AppColors.of(sheet);
      return Column(
        children: [
          for (final (mode, icon, title) in [
            (ThemeMode.light, Icons.light_mode_outlined, 'Sáng'),
            (ThemeMode.dark, Icons.dark_mode_outlined, 'Tối'),
            (ThemeMode.system, Icons.brightness_auto_outlined, 'Theo hệ thống'),
          ])
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(icon),
              selected: mode == settings.themeMode,
              selectedTileColor: colors.mintSoft,
              title: Text(title),
              trailing: mode == settings.themeMode
                  ? const Icon(Icons.check_circle_rounded)
                  : null,
              onTap: () => Navigator.pop(sheet, mode),
            ),
        ],
      );
    });
    if (mode != null && context.mounted) await settings.setThemeMode(mode);
  }

  Future<void> _leave(
    BuildContext context,
    SettingsController settings, {
    required bool keep,
  }) async {
    if (settings.loggingOut) return;
    if (!keep) {
      final confirmed = await confirmAccountAction(
        context,
        title: 'Đăng xuất?',
        detail: 'Phiên hiện tại sẽ kết thúc và tài khoản này sẽ được bỏ lưu trên thiết bị.',
        action: 'Đăng xuất',
      );
      if (!confirmed || !context.mounted) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ok = await (keep ? settings.switchAccount() : settings.logout());
    if (!ok && messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            keep ? 'Không thể lưu phiên trên thiết bị.' : 'Đã thoát trên thiết bị. Máy chủ chưa xác nhận thu hồi phiên.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final session = SessionScope.of(context);
    final scope = HomeScope.of(context);
    final account = scope.account;
    final settings = scope.settings;
    final muted = colors.textSecondary;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 23, 0, 10),
      child: Text(text, style: AppTextStyles.overline.copyWith(color: muted)),
    );

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([account, settings]),
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  AppDimensions.scrollBottomInset,
                ),
                children: [
                  Text(
                    'Cài đặt',
                    style: AppTextStyles.pageTitle.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ProfileCard(account: account),
                  heading('THIẾT BỊ CUỘC HỌP'),
                  DeviceSettingsPanel(settings: settings),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                    child: Text(
                      'Áp dụng từ lần vào phòng tiếp theo.',
                      style: AppTextStyles.caption.copyWith(color: muted),
                    ),
                  ),
                  heading('TÙY CHỌN'),
                  AccountPanel(
                    children: [
                      AccountTile(
                        icon: Icons.contrast_rounded,
                        title: 'Giao diện',
                        detail: settings.themeModeLabel,
                        onTap: () => _theme(context, settings),
                      ),
                      AccountTile(
                        icon: Icons.help_outline_rounded,
                        title: 'Trợ giúp và phản hồi',
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FeedbackScreen(session: session),
                          ),
                        ),
                      ),
                      AccountTile(
                        icon: Icons.notifications_none_rounded,
                        title: 'Chấm thông báo',
                        detail: 'Báo khi có tin chưa đọc',
                        trailing: Switch(
                          value: settings.showNotificationBadge,
                          onChanged: settings.setShowNotificationBadge,
                        ),
                        onTap: () => settings.setShowNotificationBadge(
                          !settings.showNotificationBadge,
                        ),
                      ),
                    ],
                  ),
                  if (settings.preferenceError != null)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Chưa lưu được tùy chọn. Thay đổi chỉ áp dụng trong lần mở này.',
                      ),
                    ),
                  if (account.user != null) ...[
                    heading('TÀI KHOẢN VÀ BẢO MẬT'),
                    AccountPanel(
                      children: [
                        AccountTile(
                          icon: Icons.lock_outline_rounded,
                          title: 'Đổi mật khẩu',
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  AccountSecurityScreen(account: account),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (session.remembered)
                      TextButton.icon(
                        onPressed: settings.loggingOut
                            ? null
                            : () => _leave(context, settings, keep: true),
                        icon: const Icon(
                          Icons.switch_account_outlined,
                          size: 20,
                        ),
                        label: const Text('Đổi tài khoản'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    TextButton.icon(
                      onPressed: settings.loggingOut
                          ? null
                          : () => _leave(context, settings, keep: false),
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: Text(
                        settings.loggingOut ? 'Vui lòng chờ…' : 'Đăng xuất',
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor:
                            Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFFFFA5A1)
                            : AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.account});
  final AccountController account;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final radius = BorderRadius.circular(AppDimensions.radiusLarge);
    return Material(
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.featuredGradientStart, AppColors.primary],
          ),
        ),
        child: InkWell(
          onTap: account.signedIn
              ? () => AccountScreen.open(context, account)
              : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final size in [128.0, 160.0, 192.0])
                Positioned(
                  right: 14 - size / 2,
                  top: -8 - size / 2,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .12),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 22,
                ),
                child: Row(
                  children: [
                    UserAvatar(
                      initials: account.initials,
                      imageBytes: account.avatarBytes,
                      size: 62,
                      borderColor: Colors.white,
                      borderWidth: 2,
                      backgroundColor: AppColors.mint,
                      foregroundColor: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            account.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.sectionTitle.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          if (account.user case final user?) ...[
                            const SizedBox(height: 3),
                            Text(
                              '@${user.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.cardSubtitle.copyWith(
                                color: AppColors.mint,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Xem hồ sơ',
                            style: AppTextStyles.chip.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const CircleAvatar(
                      backgroundColor: AppColors.badgeGlass,
                      radius: 17,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
