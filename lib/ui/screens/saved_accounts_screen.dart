import 'package:material_ui/material_ui.dart';

import '../../controller/auth_controller.dart';
import '../../services/storage_service.dart';
import '../components/app_button.dart';
import '../components/auth_action.dart';
import '../components/auth_layout.dart';
import '../theme/app_colors.dart';

class SavedAccountsScreen extends StatefulWidget {
  const SavedAccountsScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<SavedAccountsScreen> createState() => _SavedAccountsScreenState();
}

class _SavedAccountsScreenState extends State<SavedAccountsScreen>
    with AuthAction {
  List<SavedAccount>? _accounts;
  int? _selected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    await submit(() async {
      _accounts = await widget.auth.savedAccounts();
    });
  }

  Future<void> _select(SavedAccount account) async {
    if (busy) return;
    _selected = account.id;
    final ok = await submit(() => widget.auth.resume(account));
    if (!mounted) return;
    _selected = null;
    if (ok) {
      Navigator.pop(context, account.username);
    } else if (const {
      'SESSION_EXPIRED',
      'SESSION_INVALID',
      'SESSION_REVOKED',
    }.contains(errorCode)) {
      _removeTile(account);
    }
  }

  void _useAnotherAccount() {
    if (busy || ModalRoute.of(context)?.animation?.isCompleted == false) return;
    Navigator.pop(context, '');
  }

  void _removeTile(SavedAccount account) {
    setState(
      () => _accounts = _accounts!
          .where((item) => item.id != account.id)
          .toList(),
    );
  }

  Future<void> _forget(SavedAccount account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ lưu tài khoản?'),
        content: Text(
          'Lần sau bạn cần nhập mật khẩu để đăng nhập với tên ${account.username} trên thiết bị này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bỏ lưu'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (await submit(() => widget.auth.forget(account))) _removeTile(account);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    return AuthLayout(
      icon: Icons.people_outline_rounded,
      busy: busy,
      title: 'Chọn tài khoản',
      subtitle: accounts != null && accounts.isEmpty
          ? 'Chưa có tài khoản khả dụng. Chọn “Lưu tài khoản” khi đăng nhập để sử dụng lần sau.'
          : 'Đăng nhập nhanh bằng tài khoản đã lưu trên thiết bị.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthError(errorCode, title: 'Không thể dùng tài khoản đã lưu'),
          if (accounts == null)
            if (errorCode == null)
              const Center(child: CircularProgressIndicator())
            else
              AuthLink(label: 'Thử lại', onPressed: _load)
          else
            for (final account in accounts) ...[
              _accountTile(account),
              const SizedBox(height: 14),
            ],
          if (accounts != null || errorCode != null) ...[
            const SizedBox(height: 4),
            AbsorbPointer(
              absorbing: busy,
              child: AppButton(
                label: 'Dùng tài khoản khác',
                icon: Icons.arrow_forward_rounded,
                secondary: accounts?.isNotEmpty == true,
                onPressed: _useAnotherAccount,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _accountTile(SavedAccount account) {
    final name = account.displayName.trim().isEmpty
        ? account.username
        : account.displayName;
    final radius = BorderRadius.circular(20);
    return Material(
      color: const Color(0xF5FAFCFC),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: Colors.white),
      ),
      elevation: 4,
      shadowColor: const Color(0x230E2734),
      child: InkWell(
        borderRadius: radius,
        onTap: busy ? null : () => _select(account),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.mint,
                foregroundColor: AppColors.primary,
                child: Text(name.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      account.username,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (_selected == account.id)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Bỏ lưu ${account.username}',
                  onPressed: busy ? null : () => _forget(account),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.muted,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
