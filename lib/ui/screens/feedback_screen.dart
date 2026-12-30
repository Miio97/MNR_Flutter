import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../api/feedback_api.dart';
import '../../api/signaling_client.dart';
import '../../controller/feedback_controller.dart';
import '../../services/session_service.dart';
import '../components/account_widgets.dart';
import '../components/app_button.dart';
import '../theme/app_theme.dart';

const _labels = {'BUG': 'Báo lỗi', 'IDEA': 'Góp ý', 'HELP': 'Hỗ trợ'};

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.session, this.signal});

  final SessionService session;
  final SignalGateway? signal;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _text = TextEditingController();
  late final FeedbackController _controller;
  FeedbackKind _kind = FeedbackKind.bug;
  String? _error;
  Uint8List? _image;
  bool _picking = false;

  Future<void> _pick() async {
    if (_picking || _controller.sending) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
        requestFullMetadata: false,
      );
      if (file == null || !mounted || !_controller.active) return;
      if (await file.length() > 12 * 1024 * 1024) throw const FormatException();
      final bytes = await const MethodChannel('mmr/feedback')
          .invokeMethod<Uint8List>('compress', await file.readAsBytes());
      if (bytes == null || bytes.isEmpty || bytes.length > 60000) {
        throw const FormatException();
      }
      if (mounted && _controller.active) setState(() => _image = bytes);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'Không thể xử lý ảnh. Hãy chọn ảnh JPEG hoặc PNG khác.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = FeedbackController(
      session: widget.session,
      signal: widget.signal,
    );
    unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    _controller.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_picking ||
        _controller.sending ||
        _text.text.length > FeedbackApi.maxLength) {
      return;
    }
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'Hãy nhập nội dung phản hồi.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    try {
      await _controller.send(
        _kind,
        _text.text,
        image: _image == null ? '' : base64Encode(_image!),
      );
      if (!mounted || !_controller.active) return;
      _text.clear();
      setState(() => _image = null);
      accountMessage(context, 'Đã gửi phản hồi.');
    } on ApiException catch (error) {
      if (!mounted || !_controller.active) return;
      setState(() {
        _error = switch (error.code) {
          'TIMEOUT' || 'CONNECTION_CLOSED' || 'NETWORK_ERROR' => 'Chưa xác nhận được kết quả. Hãy làm mới lịch sử trước khi gửi lại.',
          'INVALID_REQUEST' ||
          'VALIDATION_ERROR' => 'Hãy kiểm tra lại nội dung phản hồi.',
          _ => accountError(error.code),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (!_controller.active) {
          return Scaffold(
            appBar: AppBar(title: const Text('Phản hồi')),
            body: const Center(child: Text('Hãy đăng nhập để gửi phản hồi.')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            backgroundColor: colors.background,
            foregroundColor: colors.textPrimary,
            surfaceTintColor: Colors.transparent,
            title: const Text(
              'Gửi và xem phản hồi',
              style: AppTextStyles.sectionTitle,
            ),
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: RefreshIndicator(
                  onRefresh: _controller.refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    children: [
                      _compose(colors),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Phản hồi đã gửi',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Làm mới lịch sử',
                            onPressed:
                                _controller.loading || _controller.sending
                                ? null
                                : _controller.refresh,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                      for (final item in _controller.items)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: _FeedbackCard(item: item),
                        ),
                      if (_controller.loading)
                        const LinearProgressIndicator()
                      else if (_controller.loadError != null) ...[
                        const Text('Chưa tải được lịch sử phản hồi.'),
                        TextButton(
                          onPressed: _controller.sending
                              ? null
                              : _controller.refresh,
                          child: const Text('Thử lại'),
                        ),
                      ] else if (_controller.items.isEmpty)
                        const Text('Bạn chưa gửi phản hồi nào.')
                      else if (_controller.more)
                        TextButton(
                          onPressed: _controller.sending
                              ? null
                              : () => _controller.refresh(append: true),
                          child: const Text('Xem thêm'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _compose(AppColorTokens colors) {
    final busy = _controller.sending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Loại phản hồi', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final kind in FeedbackKind.values)
              ChoiceChip(
                selected: kind == _kind,
                selectedColor: colors.mintSoft,
                checkmarkColor: colors.primary,
                label: Text(_labels[kind.code]!),
                onSelected: busy
                    ? null
                    : (_) => setState(() {
                        _kind = kind;
                        _error = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // Java kiểm tra String.length theo đơn vị UTF-16, kể cả với emoji.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _text,
          builder: (context, value, _) => TextField(
            controller: _text,
            enabled: !busy,
            minLines: 4,
            maxLines: 7,
            maxLength: FeedbackApi.maxLength,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              hintText: switch (_kind) {
                FeedbackKind.bug => 'Bạn gặp lỗi gì và khi nào lỗi xảy ra?',
                FeedbackKind.idea => 'Bạn muốn cải thiện điều gì?',
                FeedbackKind.help => 'Bạn cần hỗ trợ về vấn đề gì?',
              },
              hintMaxLines: 3,
              counterText: '${value.text.length}/${FeedbackApi.maxLength}',
              errorMaxLines: 4,
              errorText: value.text.length > FeedbackApi.maxLength
                  ? 'Nội dung vượt quá giới hạn 1500 ký tự.'
                  : _error,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (Platform.isAndroid)
          Row(
            children: [
              if (_image case final bytes?)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    bytes,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
              Expanded(
                child: TextButton.icon(
                  onPressed: busy || _picking ? null : _pick,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    _picking
                        ? 'Đang xử lý…'
                        : _image == null
                        ? 'Đính kèm ảnh'
                        : 'Đổi ảnh',
                  ),
                ),
              ),
              if (_image != null)
                IconButton(
                  tooltip: 'Bỏ ảnh',
                  onPressed: busy || _picking
                      ? null
                      : () => setState(() => _image = null),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        AppButton(
          label: busy ? 'Đang gửi…' : 'Gửi phản hồi',
          icon: Icons.send_rounded,
          loading: busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({required this.item});
  final FeedbackItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final state = switch (item.state) {
      'OPEN' => 'Đã tiếp nhận',
      'WORKING' => 'Đang xử lý',
      'DONE' => 'Đã xử lý',
      _ => 'Đã gửi',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                Text(
                  '${_labels[item.kind] ?? 'Phản hồi'} #${item.id}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.mintSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      state,
                      style: AppTextStyles.caption.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.hasImage ? '${item.date} · Có ảnh đính kèm' : item.date,
              style: AppTextStyles.caption,
            ),
            const SizedBox(height: 10),
            Text(
              item.detail,
              style: AppTextStyles.body.copyWith(color: colors.textPrimary),
            ),
            if (item.reply.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                'Nhóm hỗ trợ',
                style: AppTextStyles.chip.copyWith(color: colors.primary),
              ),
              const SizedBox(height: 4),
              Text(item.reply),
            ],
          ],
        ),
      ),
    );
  }
}
