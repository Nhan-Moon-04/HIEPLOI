import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';
import '../shell/app_shell.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _conversations = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/chat/conversations');
      final list = (res as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _conversations = list;
        _loading = false;
      });
      ref.invalidate(unreadChatCountProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _startNewChat() async {
    final api = ref.read(apiClientProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.88,
        builder: (_, scrollCtrl) => FutureBuilder<dynamic>(
          future: api.get('/chat/users'),
          builder: (ctx, snap) {
            final c = ctx.c;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bắt đầu cuộc trò chuyện', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                            ? HLEmptyState(icon: LucideIcons.circleAlert, title: 'Không tải được danh bạ', subtitle: snap.error.toString())
                            : Builder(builder: (_) {
                                final map = Map<String, dynamic>.from(snap.data as Map? ?? const {});
                                final users = (map['users'] as List? ?? const [])
                                    .map((e) => Map<String, dynamic>.from(e as Map))
                                    .toList();
                                if (users.isEmpty) {
                                  return const HLEmptyState(icon: LucideIcons.users, title: 'Không có người dùng khả dụng');
                                }
                                return ListView.separated(
                                  controller: scrollCtrl,
                                  itemCount: users.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final u = users[i];
                                    final name = (u['full_name']?.toString().trim().isNotEmpty == true)
                                        ? u['full_name'].toString()
                                        : (u['username']?.toString() ?? 'User');
                                    return HLCard(
                                      padding: const EdgeInsets.all(12),
                                      onTap: () async {
                                        Navigator.pop(ctx);
                                        try {
                                          final created = await api.post('/chat/conversations', data: {
                                            'type': 'direct',
                                            'member_ids': [u['id']],
                                          });
                                          final conv = Map<String, dynamic>.from(created as Map);
                                          if (!mounted) return;
                                          await Navigator.push(
                                            context,
                                            MaterialPageRoute(builder: (_) => _ChatRoomScreen(conversation: conv)),
                                          );
                                          _load();
                                        } catch (e) {
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                                        }
                                      },
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 18,
                                            backgroundColor: c.primarySoft,
                                            child: Text(
                                              name.substring(0, 1).toUpperCase(),
                                              style: TextStyle(fontWeight: FontWeight.w800, color: c.primary),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                                                Text('@${u['username'] ?? ''} · ${Fmt.roleVn(u['role']?.toString())}',
                                                    style: TextStyle(fontSize: 12, color: c.muted)),
                                              ],
                                            ),
                                          ),
                                          Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn nội bộ'),
        actions: [
          IconButton(
            onPressed: _startNewChat,
            icon: const Icon(LucideIcons.messageSquarePlus, size: 20),
            tooltip: 'Tin nhắn mới',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(children: [const SizedBox(height: 80), HLErrorState(message: _error!, onRetry: _load)])
                : _conversations.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.only(top: 60),
                        children: [
                          const HLEmptyState(
                            icon: LucideIcons.messageSquare,
                            title: 'Chưa có cuộc trò chuyện nào',
                            subtitle: 'Nhấn nút ở góc trên phải để gửi tin nhắn mới.',
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 108),
                        itemCount: _conversations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final conv = _conversations[i];
                          final name = conv['name']?.toString() ?? 'Cuộc trò chuyện';
                          final last = conv['last_message'] as Map?;
                          final unread = (conv['unread_count'] as num?)?.toInt() ?? 0;
                          final preview = last == null
                              ? 'Chưa có tin nhắn'
                              : (last['is_deleted'] == true
                                  ? 'Tin nhắn đã thu hồi'
                                  : ((last['content']?.toString().isNotEmpty == true)
                                      ? last['content'].toString()
                                      : (last['file_name'] != null ? '[Tệp] ${last['file_name']}' : '[Tệp đính kèm]')));

                          return HLCard(
                            padding: const EdgeInsets.all(13),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => _ChatRoomScreen(conversation: conv)),
                              );
                              _load();
                            },
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 21,
                                  backgroundColor: c.primarySoft,
                                  child: Text(
                                    name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'H',
                                    style: TextStyle(fontWeight: FontWeight.w800, color: c.primary),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: c.text),
                                            ),
                                          ),
                                          if (last != null)
                                            Text(
                                              Fmt.dateTimeVn(last['created_at']?.toString()),
                                              style: TextStyle(fontSize: 11, color: c.muted),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              preview,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w400,
                                                color: unread > 0 ? c.text : c.muted,
                                              ),
                                            ),
                                          ),
                                          if (unread > 0) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(color: c.danger, borderRadius: BorderRadius.circular(10)),
                                              child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}

class _ChatRoomScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> conversation;

  const _ChatRoomScreen({required this.conversation});

  @override
  ConsumerState<_ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<_ChatRoomScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _loading = true;
  bool _sending = false;
  String? _error;
  List<Map<String, dynamic>> _messages = [];

  int get _convId => (widget.conversation['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.get('/chat/conversations/$_convId/messages', query: {'limit': 60});
      final map = Map<String, dynamic>.from(res as Map);
      final msgs = (map['messages'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      try {
        await api.put('/chat/conversations/$_convId/read');
        ref.invalidate(unreadChatCountProvider);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/chat/conversations/$_convId/messages',
        data: {'content': text},
      );
      _inputCtrl.clear();
      if (!mounted) return;
      setState(() {
        _messages.add(Map<String, dynamic>.from(res as Map));
        _sending = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final meId = ref.watch(authProvider).user?.id;
    final title = widget.conversation['name']?.toString() ?? 'Cuộc trò chuyện';

    return Scaffold(
      appBar: AppBar(
        title: Text(title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            tooltip: 'Tải mới',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? HLErrorState(message: _error!, onRetry: _load)
                    : _messages.isEmpty
                        ? const HLEmptyState(icon: LucideIcons.messageSquare, title: 'Hãy bắt đầu cuộc trò chuyện')
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            itemCount: _messages.length,
                            itemBuilder: (_, i) {
                              final m = _messages[i];
                              final mine = m['sender_id'] == meId;
                              final deleted = m['is_deleted'] == true;
                              final msgType = m['message_type']?.toString() ?? 'text';
                              final fileUrl = m['file_url']?.toString();

                              return Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: mine ? c.primary : c.surface,
                                    borderRadius: BorderRadius.circular(15),
                                    border: mine ? null : Border.all(color: c.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!mine)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 3),
                                          child: Text(
                                            m['sender_name']?.toString() ?? m['sender_username']?.toString() ?? '',
                                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.primary),
                                          ),
                                        ),
                                      if (deleted)
                                        Text(
                                          'Tin nhắn đã thu hồi',
                                          style: TextStyle(
                                            fontStyle: FontStyle.italic,
                                            fontSize: 13,
                                            color: mine ? c.onPrimary.withValues(alpha: 0.8) : c.muted,
                                          ),
                                        )
                                      else ...[
                                        if (msgType == 'image' && fileUrl != null && fileUrl.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 6),
                                            child: _AuthChatImage(fileUrl: fileUrl),
                                          )
                                        else if (fileUrl != null && fileUrl.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 4),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(LucideIcons.paperclip, size: 14, color: mine ? c.onPrimary : c.primary),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    m['file_name']?.toString() ?? 'Tệp đính kèm',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w600,
                                                      color: mine ? c.onPrimary : c.primary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        if ((m['content']?.toString() ?? '').isNotEmpty)
                                          Text(
                                            m['content'].toString(),
                                            style: TextStyle(fontSize: 14, color: mine ? c.onPrimary : c.text),
                                          ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        Fmt.dateTimeVn(m['created_at']?.toString()),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: mine ? c.onPrimary.withValues(alpha: 0.72) : c.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: 'Nhập tin nhắn...'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending ? null : _send,
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 46), padding: EdgeInsets.zero),
                    child: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(LucideIcons.send, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fetches protected /api/chat/files/* images with JWT Bearer authorization
class _AuthChatImage extends ConsumerStatefulWidget {
  final String fileUrl;
  const _AuthChatImage({required this.fileUrl});

  @override
  ConsumerState<_AuthChatImage> createState() => _AuthChatImageState();
}

class _AuthChatImageState extends ConsumerState<_AuthChatImage> {
  late Future<Uint8List> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(apiClientProvider).getBytes(widget.fileUrl);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            width: 160,
            height: 110,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (snap.hasError || !snap.hasData || snap.data!.isEmpty) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(LucideIcons.image, size: 15),
              SizedBox(width: 6),
              Text('Không tải được ảnh', style: TextStyle(fontSize: 12)),
            ],
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(snap.data!, fit: BoxFit.cover, width: 210),
        );
      },
    );
  }
}
