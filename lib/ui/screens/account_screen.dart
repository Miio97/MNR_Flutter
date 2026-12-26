import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/account_controller.dart';
import '../../controller/auth_controller.dart';
import '../components/account_widgets.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../components/user_avatar.dart';
import '../theme/app_theme.dart';
import 'account_security_screen.dart';

enum _PhotoAction { gallery, camera, remove }

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.account});

  final AccountController account;

  static Future<void> open(BuildContext context, AccountController account) =>
      Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => AccountScreen(account: account)),
      );

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> with AuthAction {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _username, _email;
  late final int? _id;
  bool _choosingPhoto = false;
  bool _confirming = false;

  AccountController get account => widget.account;
  bool get _active => _id != null && account.user?.id == _id;
  bool get _locked => busy || _choosingPhoto;
  bool get _changed =>
      _name.text.trim() != account.displayName ||
      _username.text != account.user?.username ||
      _email.text.trim() != account.email;

  @override
  void initState() {
    super.initState();
    _id = account.user?.id;
    _name = TextEditingController(text: account.displayName);
    _username = TextEditingController(text: account.user?.username);
    _email = TextEditingController(text: account.email);
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _discard() async {
    if (_locked || _confirming || !_active) return;
    _confirming = true;
    final discard = await confirmAccountAction(
      context,
      title: 'Bỏ thay đổi?',
      detail: 'Thông tin hồ sơ bạn vừa sửa chưa được lưu.',
      action: 'Bỏ thay đổi',
    );
    _confirming = false;
    if (mounted && _active && discard) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (!_active || _locked || !_changed || !_form.currentState!.validate()) {
      return;
    }
    final emailChanged = _email.text.trim() != account.email;
    final ok = await submit(
      () => account.updateProfile(
        displayName: _name.text,
        username: _username.text,
        email: _email.text,
      ),
    );
    if (!mounted || !ok || !_active) return;
    _name.text = account.displayName;
    _username.text = account.user!.username;
    _email.text = account.email;
    accountMessage(
      context,
      emailChanged && !account.user!.emailVerified
          ? 'Đã lưu hồ sơ. Hãy xác minh địa chỉ email mới.'
          : 'Đã lưu thay đổi.',
    );
  }

  Future<void> _photoOptions() async {
    if (!_active || _locked || account.loadingAvatar) return;
    FocusScope.of(context).unfocus();
    final action = await accountSheet<_PhotoAction>(
      context,
      'Ảnh đại diện',
      (sheet) => Column(
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Chọn từ thư viện'),
            onTap: () => Navigator.pop(sheet, _PhotoAction.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Chụp ảnh mới'),
            onTap: () => Navigator.pop(sheet, _PhotoAction.camera),
          ),
          if (account.avatarBytes != null)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Xóa ảnh đại diện'),
              onTap: () => Navigator.pop(sheet, _PhotoAction.remove),
            ),
        ],
      ),
    );
    if (!mounted || !_active || action == null) return;
    setState(() => _choosingPhoto = true);
    try {
      if (action == _PhotoAction.remove) {
        final remove = await confirmAccountAction(
          context,
          title: 'Xóa ảnh đại diện?',
          detail: 'Ảnh sẽ được thay bằng chữ cái đầu của tên bạn trên mọi thiết bị.',
          action: 'Xóa ảnh',
        );
        if (!mounted || !_active || !remove) return;
        await account.deleteAvatar();
        if (mounted && _active) accountMessage(context, 'Đã xóa ảnh đại diện.');
        return;
      }
      final file = await ImagePicker().pickImage(
        source: action == _PhotoAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      if (!mounted || file == null || !_active) return;
      if (await file.length() > 5 * 1024 * 1024) {
        throw const ApiException('AVATAR_TOO_LARGE');
      }
      final bytes = await file.readAsBytes();
      if (!mounted || !_active) return;
      final save = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Ảnh đại diện mới'),
          content: SizedBox.square(
            dimension: 208,
            child: Center(
              child: ClipOval(
                child: Image.memory(
                  bytes,
                  width: 208,
                  height: 208,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(Icons.broken_image_outlined, size: 42),
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Dùng ảnh này'),
            ),
          ],
        ),
      );
      if (!mounted || !_active || save != true) return;
      await account.uploadAvatar(bytes);
      if (mounted && _active) {
        accountMessage(context, 'Đã cập nhật ảnh đại diện.');
      }
    } on ApiException catch (e) {
      if (mounted && _active) accountMessage(context, accountError(e.code));
    } on PlatformException catch (e) {
      if (mounted && _active) {
        accountMessage(
          context,
          e.code.contains('denied')
              ? 'Hãy cấp quyền truy cập trong cài đặt của thiết bị, rồi thử lại.'
              : 'Không mở được trình chọn ảnh. Hãy thử lại.',
        );
      }
    } on Exception {
      if (mounted && _active) {
        accountMessage(context, 'Không đọc được ảnh. Hãy chọn ảnh khác.');
      }
    } finally {
      if (mounted) setState(() => _choosingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        if (!_active) return const Scaffold();
        return PopScope(
          canPop: !_locked && !_changed,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _changed) _discard();
          },
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: colors.background,
              surfaceTintColor: Colors.transparent,
              foregroundColor: colors.textPrimary,
              leading: IconButton(
                tooltip: 'Quay lại',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _locked ? null : () => Navigator.maybePop(context),
              ),
              title: const Text('Hồ sơ', style: AppTextStyles.sectionTitle),
            ),
            body: SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _avatar(colors),
                        const SizedBox(height: 24),
                        _details(colors),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _avatar(AppColorTokens colors) {
    final pending = account.loadingAvatar || _choosingPhoto;
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Thay ảnh đại diện',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: pending || busy ? null : _photoOptions,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.mintBorder, width: 2),
                  ),
                  child: UserAvatar(
                    initials: account.initials,
                    imageBytes: account.avatarBytes,
                    size: 96,
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.background, width: 3),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: pending
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.photo_camera_outlined,
                          size: 20,
                          color: Colors.white,
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          account.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyles.userGreetingName.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '@${account.user!.username}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.body.copyWith(color: colors.textSecondary),
        ),
        if (account.error != null && !pending)
          TextButton.icon(
            onPressed: busy
                ? null
                : () => account.refreshAvatar(ignoreCache: true),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tải lại ảnh đại diện'),
          ),
      ],
    );
  }

  Widget _details(AppColorTokens colors) {
    final changedEmail = _email.text.trim() != account.email;
    final verified = !changedEmail && account.user!.emailVerified;
    return Form(
      key: _form,
      onChanged: () => setState(() => errorCode = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Tên hiển thị',
            hint: 'Nhập họ và tên',
            controller: _name,
            capitalization: TextCapitalization.words,
            validator: AuthValidation.displayName,
            enabled: !_locked,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Tên đăng nhập',
            hint: 'Không chứa khoảng trắng',
            controller: _username,
            validator: AuthValidation.newUsername,
            enabled: !_locked,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Email',
            hint: 'Nhập địa chỉ email',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            enabled: !_locked,
            validator: AuthValidation.email,
            onDone: _save,
          ),
          if (!changedEmail && !verified && account.email.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                label: const Text('Xác minh email'),
                onPressed: _locked
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AccountSecurityScreen(
                            account: account,
                            verifyEmail: true,
                          ),
                        ),
                      ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Icon(
                    verified
                        ? Icons.verified_rounded
                        : Icons.info_outline_rounded,
                    size: 17,
                    color: verified ? colors.primary : colors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      verified
                          ? 'Email đã xác minh'
                          : changedEmail
                          ? 'Bạn cần xác minh email mới sau khi lưu.'
                          : 'Thêm email để nhận mã khôi phục.',
                      style: AppTextStyles.cardSubtitle.copyWith(
                        color: verified ? colors.primary : colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (errorCode != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  accountError(errorCode!),
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFFFA5A1)
                        : AppColors.error,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 24),
          AppButton(
            label: busy ? 'Đang lưu…' : 'Lưu thay đổi',
            onPressed: _changed && !_locked ? _save : null,
            icon: _changed ? Icons.check_rounded : null,
            loading: busy,
          ),
        ],
      ),
    );
  }
}
