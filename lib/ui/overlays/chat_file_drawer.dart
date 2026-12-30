import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../controller/chat_controller.dart';
import '../../controller/file_controller.dart';
import '../../model/meeting_file.dart';
import '../../model/search_text.dart';
import '../components/chat_input.dart';
import '../components/file_item.dart';
import '../components/file_progress.dart';
import '../components/meeting_widgets.dart';
import '../components/message_bubble.dart';

/// Hai tab trên card trượt 3/4 từ cạnh phải của phòng họp.
enum ChatFileTab { chat, files }

/// Mở card Trò chuyện & Tệp chia sẻ trượt từ cạnh phải sang, chiếm khoảng 3/4 chiều rộng
/// và đè nổi lên giao diện phòng họp đang chạy trực tiếp ở phía dưới.
Future<void> showChatFileDrawer(
  BuildContext context, {
  required ChatController chatController,
  required FileController fileController,
  ChatFileTab initialTab = ChatFileTab.chat,
  int? focusId,
  bool canChat = true,
  String draft = '',
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng bảng trò chuyện và tệp',
    barrierColor: const Color(0x4D0A1D1F),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Theme(
        data: meetingTheme(),
        child: ChatFileDrawer(
          chatController: chatController,
          fileController: fileController,
          initialTab: initialTab,
          focusId: focusId,
          canChat: canChat,
          draft: draft,
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

/// Card kính mờ (frosted glass) trượt từ phải sang chiếm ~3/4 màn hình,
/// tích hợp 2 tab chuyển nhanh [Trò chuyện | Tệp chia sẻ].
class ChatFileDrawer extends StatefulWidget {
  const ChatFileDrawer({
    super.key,
    required this.chatController,
    required this.fileController,
    this.initialTab = ChatFileTab.chat,
    this.focusId,
    this.canChat = true,
    this.draft = '',
  });

  final ChatController chatController;
  final FileController fileController;
  final ChatFileTab initialTab;
  final int? focusId;
  final bool canChat;
  final String draft;

  @override
  State<ChatFileDrawer> createState() => _ChatFileDrawerState();
}

class _ChatFileDrawerState extends State<ChatFileDrawer> {
  late ChatFileTab _tab;
  final TextEditingController _chatInput = TextEditingController();
  final ScrollController _chatScroll = ScrollController();
  final _target = GlobalKey();
  bool _locating = false;
  String? _inlineNotice;
  String? _query;
  int _lastRenderedMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _chatInput.text = widget.draft;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncPanelOpenFlags();
    });
    _chatScroll.addListener(_onChatScrolled);
    widget.chatController.addListener(_onChatChanged);
    _lastRenderedMessageCount = widget.chatController.entries.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.focusId == null) {
        _scrollToBottom(jump: true);
      } else {
        unawaited(_locate());
      }
    });
  }

  Future<void> _locate() async {
    // Variable height bubbles are built lazily. Visit one viewport at a time.
    _locating = true;
    try {
      final items = widget.chatController.entries;
      if (items.any((e) => e.serverId == widget.focusId)) {
        for (
          var i = 0;
          i <= items.length && mounted && _chatScroll.hasClients;
          i++
        ) {
          final target = _target.currentContext;
          if (target != null && target.mounted) {
            await Scrollable.ensureVisible(target, alignment: .25);
            return;
          }
          final pos = _chatScroll.position;
          if (pos.extentAfter <= 0) break;
          _chatScroll.jumpTo(
            (pos.pixels + pos.viewportDimension).clamp(
              0.0,
              pos.maxScrollExtent,
            ),
          );
          await WidgetsBinding.instance.endOfFrame;
        }
      }
      if (mounted) {
        setState(
          () => _inlineNotice = 'Tin nhắn gốc không còn trong danh sách.',
        );
      }
    } finally {
      _locating = false;
    }
  }

  @override
  void dispose() {
    widget.chatController.removeListener(_onChatChanged);
    final chat = widget.chatController;
    final files = widget.fileController;
    // Không phát thông báo trong lúc cây widget đang bị gỡ (unmount).
    scheduleMicrotask(() {
      try {
        chat.setPanelOpen(false);
        files.setPanelOpen(false);
      } catch (_) {}
    });
    _chatScroll.removeListener(_onChatScrolled);
    _chatScroll.dispose();
    _chatInput.dispose();
    super.dispose();
  }

  void _syncPanelOpenFlags() {
    widget.chatController.setPanelOpen(_tab == ChatFileTab.chat);
    widget.fileController.setPanelOpen(_tab == ChatFileTab.files);
  }

  void _switchTab(ChatFileTab next) {
    if (_tab == next) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = next;
      _inlineNotice = null;
    });
    _syncPanelOpenFlags();
    if (next == ChatFileTab.chat) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToBottom(jump: true),
      );
    }
  }

  void _onChatScrolled() {
    if (_locating) return;
    if (!_chatScroll.hasClients) return;
    if (_chatScroll.position.pixels <= 48 &&
        widget.chatController.hasMoreHistory &&
        !widget.chatController.loadingOlder) {
      _loadOlderKeepingScroll();
    }
  }

  Future<void> _loadOlderKeepingScroll() async {
    final beforeMax = _chatScroll.hasClients
        ? _chatScroll.position.maxScrollExtent
        : 0.0;
    final beforePixels = _chatScroll.hasClients
        ? _chatScroll.position.pixels
        : 0.0;
    await widget.chatController.loadMoreHistory();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScroll.hasClients) return;
      final delta = _chatScroll.position.maxScrollExtent - beforeMax;
      if (delta > 0) {
        _chatScroll.jumpTo(beforePixels + delta);
      }
    });
  }

  void _onChatChanged() {
    if (!mounted || _locating) return;
    final currentCount = widget.chatController.entries.length;
    final nearBottom =
        !_chatScroll.hasClients ||
        (_chatScroll.position.maxScrollExtent - _chatScroll.position.pixels) <
            120;
    if (currentCount > _lastRenderedMessageCount && nearBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
    _lastRenderedMessageCount = currentCount;
  }

  void _scrollToBottom({bool jump = false}) {
    if (!_chatScroll.hasClients) return;
    final target = _chatScroll.position.maxScrollExtent;
    if (jump) {
      _chatScroll.jumpTo(target);
    } else {
      _chatScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _handleSendChat() async {
    if (!widget.canChat) {
      setState(() => _inlineNotice = 'Chủ phòng đã tắt quyền gửi tin nhắn.');
      return;
    }
    final raw = _chatInput.text;
    if (raw.trim().isEmpty) return;
    final check = ChatController.sanitizeContent(
      raw,
      maxLength: widget.chatController.maxMessageLength,
    );
    if (check.error != null) {
      setState(() => _inlineNotice = check.error);
      return;
    }
    _chatInput.clear();
    setState(() => _inlineNotice = null);
    final err = await widget.chatController.send(raw);
    if (!mounted) return;
    if (err != null) {
      setState(() => _inlineNotice = err);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  Future<void> _handlePickFiles() async {
    setState(() => _inlineNotice = null);
    final err = await widget.fileController.pickAndSendFiles();
    if (mounted && err != null) {
      setState(() => _inlineNotice = err);
    }
  }

  Rect? _originFromContext(BuildContext btnContext) {
    final obj = btnContext.findRenderObject();
    if (obj is RenderBox && obj.hasSize && obj.size.width > 0) {
      return obj.localToGlobal(Offset.zero) & obj.size;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final wide = size.width > size.height;
    final cardWidth = wide
        ? (size.width * 0.72).clamp(280.0, 420.0)
        : (size.width * 0.76).clamp(260.0, 440.0);

    final merged = Listenable.merge([
      widget.chatController,
      widget.fileController,
    ]);

    return SafeArea(
      child: Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) > 320) {
              Navigator.of(context).maybePop();
            }
          },
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SizedBox(
              width: cardWidth,
              height: double.infinity,
              child: Material(
                color: Colors.transparent,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x330B2220),
                        blurRadius: 28,
                        offset: Offset(-8, 0),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(28),
                    ),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xF2F6FAF9),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(28),
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                            width: 1.3,
                          ),
                        ),
                        child: ListenableBuilder(
                          listenable: merged,
                          builder: (context, _) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildHeader(context),
                                if (_inlineNotice != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      0,
                                      14,
                                      8,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: box(
                                        dangerTint,
                                        12,
                                        pink.withValues(alpha: 0.3),
                                      ),
                                      child: label(
                                        _inlineNotice!,
                                        size: 12,
                                        color: pink,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: _tab == ChatFileTab.chat
                                      ? _buildChatBody()
                                      : _buildFilesBody(),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final chatUnread = widget.chatController.unreadCount;
    final fileUnread = widget.fileController.unreadCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(
                child: label(
                  _tab == ChatFileTab.chat ? 'Trò chuyện' : 'Chia sẻ tệp',
                  size: 19,
                  bold: true,
                  lines: 1,
                ),
              ),
              if (_tab == ChatFileTab.chat)
                IconButton(
                  tooltip: _query == null ? 'Tìm tin nhắn' : 'Dừng tìm kiếm',
                  onPressed: () =>
                      setState(() => _query = _query == null ? '' : null),
                  icon: Icon(_query == null ? Icons.search : Icons.search_off),
                ),
              IconButton(
                tooltip: 'Đóng',
                onPressed: () => Navigator.of(context).pop(),
                icon: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: box(surface, 12),
                  child: const Icon(Icons.close_rounded, size: 19, color: ink),
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: box(const Color(0xFFE7F0EE), 14, Colors.transparent),
            child: Row(
              children: [
                Expanded(
                  child: _TabPill(
                    title: 'Trò chuyện',
                    icon: Icons.chat_bubble_outline_rounded,
                    selected: _tab == ChatFileTab.chat,
                    unreadCount: chatUnread,
                    onTap: () => _switchTab(ChatFileTab.chat),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _TabPill(
                    title: 'Tệp chia sẻ',
                    icon: Icons.folder_open_rounded,
                    selected: _tab == ChatFileTab.files,
                    unreadCount: fileUnread,
                    onTap: () => _switchTab(ChatFileTab.files),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _messageActions(ChatEntry entry) async {
    final chat = widget.chatController;
    final pinned = chat.pinned?.serverId == entry.serverId;
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(
                  pinned ? 'Bỏ ghim' : 'Ghim cho tôi trong phiên này',
                ),
                onTap: () => Navigator.pop(ctx, 'pin'),
              ),
              if (widget.canChat) ...[
                ListTile(
                  leading: const Icon(Icons.reply),
                  title: const Text('Trả lời bằng trích dẫn'),
                  subtitle: const Text('Soạn tin nhắn cho cả phòng'),
                  onTap: () => Navigator.pop(ctx, 'reply'),
                ),
                Wrap(
                  children: [
                    for (final emoji in ['👍', '❤️', '👏', '😂', '😮'])
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, emoji),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'pin') {
      chat.pin(pinned ? null : entry.serverId);
      return;
    }
    final text = entry.content.replaceAll(RegExp(r'\s+'), ' ').characters;
    final excerpt = text.take(80).join() + (text.length > 80 ? '…' : '');
    final reaction = action == 'reply' ? '' : '$action ';
    final draft =
        '↪ ${entry.displayName} «$excerpt» $reaction${_chatInput.text}';
    _chatInput.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    setState(() => _query = null);
  }

  Widget _buildChatBody() {
    final chat = widget.chatController;
    final query = searchText(_query ?? '');
    final entries = query.isEmpty
        ? chat.entries
        : chat.entries
              .where(
                (e) =>
                    searchText(e.displayName).contains(query) ||
                    searchText(e.content).contains(query),
              )
              .toList();
    final myId = chat.currentUserId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_query != null)
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Tìm trong tin đã tải',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (q) => setState(() => _query = q),
          )
        else if (chat.pinned case final pin?)
          ListTile(
            dense: true,
            leading: const Icon(Icons.push_pin, size: 16),
            title: Text(
              '${pin.displayName} · ${pin.content}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Bỏ ghim',
              icon: const Icon(Icons.close),
              onPressed: () => chat.pin(null),
            ),
            onTap: () => _messageActions(pin),
          ),
        if (chat.loadingInitial && entries.isEmpty)
          const LinearProgressIndicator(minHeight: 2),
        if (chat.historyError != null && entries.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 10,
              children: [
                label(chat.historyError!, color: pink, align: TextAlign.center),
                action('Thử lại', chat.loadInitialHistory),
              ],
            ),
          ),
        Expanded(
          child: entries.isEmpty && query.isNotEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Không tìm thấy tin nhắn'),
                        if (chat.hasMoreHistory)
                          TextButton(
                            onPressed: chat.loadingOlder
                                ? null
                                : _loadOlderKeepingScroll,
                            child: const Text('Tải tin cũ hơn'),
                          ),
                      ],
                    ),
                  ),
                )
              : entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        const Icon(
                          Icons.forum_outlined,
                          size: 36,
                          color: muted,
                        ),
                        label(
                          chat.isConnectedRoom
                              ? 'Chưa có tin nhắn nào'
                              : 'Chưa kết nối máy chủ trò chuyện',
                          bold: true,
                          align: TextAlign.center,
                        ),
                        label(
                          chat.isConnectedRoom
                              ? 'Mọi người trong phòng đều thấy tin nhắn tại đây.'
                              : 'Hãy vào một phòng họp thực tế để gửi và nhận tin nhắn.',
                          size: 12,
                          color: muted,
                          align: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _chatScroll,
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                  itemCount: entries.length + (chat.hasMoreHistory ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (chat.hasMoreHistory && index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Center(
                          child: chat.loadingOlder
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : TextButton(
                                  onPressed: _loadOlderKeepingScroll,
                                  child: const Text('Tải tin cũ hơn'),
                                ),
                        ),
                      );
                    }
                    final itemIndex = chat.hasMoreHistory ? index - 1 : index;
                    final entry = entries[itemIndex];
                    final prev = itemIndex > 0 ? entries[itemIndex - 1] : null;
                    final dayStr = _formatDate(entry.sentAt);
                    final showDay =
                        prev == null || _formatDate(prev.sentAt) != dayStr;

                    final selected =
                        widget.focusId != null &&
                        entry.serverId == widget.focusId;
                    return Container(
                      key: selected ? _target : null,
                      color: selected ? mint.withValues(alpha: .16) : null,
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          if (showDay)
                            Center(
                              child: label(dayStr, size: 11.5, color: muted),
                            ),
                          GestureDetector(
                            onLongPress: entry.serverId == null
                                ? null
                                : () => _messageActions(entry),
                            child: ChatEntryBubble(
                              entry: entry,
                              mine: entry.isMine(myId),
                              onRetry: entry.canRetry
                                  ? () => chat.retry(entry.clientMessageId!)
                                  : null,
                              onDiscard: entry.canRetry
                                  ? () => chat.discardDraft(
                                      entry.clientMessageId!,
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: const BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: line)),
          ),
          child: ChatInput(
            input: _chatInput,
            busy: !widget.canChat,
            send: _handleSendChat,
          ),
        ),
      ],
    );
  }

  Widget _buildFilesBody() {
    final fc = widget.fileController;
    final uploads = fc.uploads;
    final catalog = fc.files;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: fc.pickingFiles ? null : _handlePickFiles,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: box(tint, 16, mint),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: box(surface, 12),
                    child: fc.pickingFiles
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.upload_file_rounded,
                            color: mint,
                            size: 22,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Chọn tệp từ thiết bị', color: mint, bold: true),
                        label(
                          'Mở trình chọn tệp hệ thống và gửi ngay',
                          size: 11.5,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (fc.loadingCatalog && catalog.isEmpty)
          const LinearProgressIndicator(minHeight: 2),
        if (fc.catalogError != null && catalog.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              spacing: 8,
              children: [
                label(fc.catalogError!, color: pink, align: TextAlign.center),
                action('Tải lại danh sách', fc.refreshCatalog),
              ],
            ),
          ),
        Expanded(
          child: (uploads.isEmpty && catalog.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        const Icon(
                          Icons.folder_off_outlined,
                          size: 36,
                          color: muted,
                        ),
                        label(
                          fc.isConnectedRoom
                              ? 'Chưa có tệp chia sẻ'
                              : 'Chưa kết nối máy chủ tệp',
                          bold: true,
                          align: TextAlign.center,
                        ),
                        label(
                          fc.isConnectedRoom
                              ? 'Chọn tệp ở trên để gửi cho mọi người trong phòng.'
                              : 'Hãy vào một phòng họp thực tế để gửi và tải tệp.',
                          size: 12,
                          color: muted,
                          align: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  children: [
                    if (uploads.isNotEmpty) ...[
                      label('ĐANG GỬI', size: 11.5, color: muted, bold: true),
                      const SizedBox(height: 8),
                      for (final task in uploads) ...[
                        FileUploadProgressCard(
                          task: task,
                          onCancel: () => fc.cancelUpload(task.uuid),
                          onRetry: () => fc.retryUpload(task.uuid),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 6),
                    ],
                    if (catalog.isNotEmpty) ...[
                      Row(
                        children: [
                          Expanded(
                            child: label(
                              'TỆP TRONG PHÒNG (${catalog.length})',
                              size: 11.5,
                              color: muted,
                              bold: true,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Làm mới danh sách',
                            visualDensity: VisualDensity.compact,
                            onPressed: fc.refreshCatalog,
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 18,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final MeetingFile f in catalog) ...[
                        MeetingFileItemCard(
                          file: f,
                          downloadState: fc.downloadStateOf(f.catalogKey),
                          isOwnedP2pShare: fc.isOwnedP2pShare(f),
                          onDownloadOrExport: (btnCtx) => fc.downloadAndExport(
                            f,
                            sharePositionOrigin: _originFromContext(btnCtx),
                          ),
                          onCancelDownload: () =>
                              fc.cancelDownload(f.catalogKey),
                          onStopSharing: fc.isOwnedP2pShare(f)
                              ? () => fc.stopSharingP2pFile(f)
                              : null,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  static String _formatDate(DateTime utcOrLocal) {
    final d = utcOrLocal.toLocal();
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.title,
    required this.icon,
    required this.selected,
    required this.unreadCount,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool selected;
  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? surface : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x140E2E2A),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            Icon(icon, size: 16, color: selected ? mint : muted),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type(
                  12.5,
                  selected ? mint : muted,
                  selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (unreadCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: const BoxDecoration(
                  color: pink,
                  borderRadius: BorderRadius.all(Radius.circular(99)),
                ),
                child: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: type(10, surface, FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
