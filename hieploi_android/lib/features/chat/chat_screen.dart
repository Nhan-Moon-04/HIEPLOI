import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _search = '';
  List<Map<String, dynamic>> _conversations = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/chat/conversations');
      final list = (res as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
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
    var filterText = '';
    final usersFuture = api.get('/chat/users');

    showXSheet(
      context,
      title: 'Tin nhắn mới',
      subtitle: 'Chọn đồng nghiệp để bắt đầu cuộc trò chuyện',
      expand: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = ctx.c;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Tìm tên hoặc tài khoản…',
                    prefixIcon: Icon(LucideIcons.search, size: 17),
                  ),
                  onChanged: (v) => setSheetState(() => filterText = v),
                ),
              ),
              Expanded(
                child: FutureBuilder<dynamic>(
                  future: usersFuture,
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return XEmpty(
                        icon: LucideIcons.circleAlert,
                        title: 'Không tải được danh bạ',
                        subtitle: snap.error.toString(),
                      );
                    }
                    final map = Map<String, dynamic>.from(snap.data as Map? ?? const {});
                    final allUsers = (map['users'] as List? ?? const [])
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();
                    final q = Fmt.normalize(filterText);
                    final users = allUsers.where((u) {
                      if (q.isEmpty) return true;
                      return Fmt.normalize('${u['full_name'] ?? ''} ${u['username'] ?? ''} ${u['role'] ?? ''}').contains(q);
                    }).toList();

                    if (users.isEmpty) {
                      return const XEmpty(icon: LucideIcons.users, title: 'Không tìm thấy người dùng');
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      itemCount: users.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final u = users[i];
                        final name = (u['full_name']?.toString().trim().isNotEmpty == true)
                            ? u['full_name'].toString()
                            : (u['username']?.toString() ?? 'User');
                        return XCard(
                          onTap: () async {
                            Navigator.pop(ctx);
                            try {
                              final created = await api.post('/chat/conversations', data: {
                                'type': 'direct',
                                'member_ids': [u['id']],
                              });
                              final conv = Map<String, dynamic>.from(created as Map);
                              if (!mounted) return;
                              await pushPage(context, _ChatRoomScreen(conversation: conv));
                              _load();
                            } catch (e) {
                              if (!mounted) return;
                              showSnack(context, e.toString(), error: true);
                            }
                          },
                          child: Row(
                            children: [
                              XAvatar(name: name, radius: 19),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                                    Text(
                                      '@${u['username'] ?? ''}',
                                      style: TextStyle(fontSize: 12, color: c.muted),
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(Fmt.roleVn(u['role']?.toString()), tone: Tone.neutral, dense: true),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = Fmt.normalize(_search);
    final filtered = _conversations.where((conv) {
      if (q.isEmpty) return true;
      final last = conv['last_message'] as Map?;
      final hay = Fmt.normalize('${conv['name'] ?? ''} ${last?['content'] ?? ''}');
      return hay.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn nội bộ'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PressScale(
              onTap: _startNewChat,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: c.primarySoft,
                  borderRadius: BorderRadius.circular(Sp.rPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.messageSquarePlus, size: 15, color: c.primary),
                    const SizedBox(width: 5),
                    Text('Mới', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.primary)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: XConstrainedBody(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
            children: [
              TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Tìm cuộc trò chuyện…',
                  prefixIcon: const Icon(LucideIcons.search, size: 17),
                  suffixIcon: _search.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _search = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                XError(message: _error!, onRetry: _load)
              else if (filtered.isEmpty)
                XEmpty(
                  icon: LucideIcons.messageSquare,
                  title: _conversations.isEmpty ? 'Chưa có cuộc trò chuyện nào' : 'Không tìm thấy kết quả',
                  subtitle: _conversations.isEmpty
                      ? 'Nhấn nút "Mới" ở góc trên phải để nhắn tin cho đồng nghiệp.'
                      : 'Thử nhập từ khóa khác.',
                  action: _conversations.isEmpty
                      ? FilledButton.icon(
                          onPressed: _startNewChat,
                          icon: const Icon(LucideIcons.messageSquarePlus, size: 16),
                          label: const Text('Bắt đầu trò chuyện'),
                        )
                      : null,
                )
              else
                for (final conv in filtered) ...[
                  Builder(builder: (_) {
                    final name = conv['name']?.toString() ?? 'Cuộc trò chuyện';
                    final last = conv['last_message'] as Map?;
                    final unread = Fmt.toInt(conv['unread_count']);
                    final preview = last == null
                        ? 'Chưa có tin nhắn'
                        : (last['is_deleted'] == true
                            ? 'Tin nhắn đã thu hồi'
                            : ((last['content']?.toString().isNotEmpty == true)
                                ? last['content'].toString()
                                : (last['file_name'] != null ? '[Tệp] ${last['file_name']}' : '[Tệp đính kèm]')));

                    return XCard(
                      accent: unread > 0 ? c.primary : null,
                      onTap: () async {
                        await pushPage(context, _ChatRoomScreen(conversation: conv));
                        _load();
                      },
                      child: Row(
                        children: [
                          XAvatar(name: name, radius: 22),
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
                                        style: TextStyle(
                                          fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w700,
                                          fontSize: 14.5,
                                          color: c.text,
                                        ),
                                      ),
                                    ),
                                    if (last != null) ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        _shortTime(last['created_at']?.toString()),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
                                          color: unread > 0 ? c.primary : c.muted,
                                        ),
                                      ),
                                    ],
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
                                          fontSize: 13,
                                          fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                                          color: unread > 0 ? c.text : c.muted,
                                        ),
                                      ),
                                    ),
                                    if (unread > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
                                        decoration: BoxDecoration(
                                          color: c.danger,
                                          borderRadius: BorderRadius.circular(Sp.rPill),
                                        ),
                                        child: Text(
                                          unread > 99 ? '99+' : '$unread',
                                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                        ),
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
                  }),
                  const SizedBox(height: 9),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

DateTime? _parseUtcLocal(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  try {
    final s = iso.trim();
    final normalized = RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false).hasMatch(s) ? s : '${s}Z';
    return DateTime.parse(normalized).toLocal();
  } catch (_) {
    return null;
  }
}

String _shortTime(String? iso) {
  final dt = _parseUtcLocal(iso);
  if (dt == null) return '';
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return DateFormat('HH:mm').format(dt);
  }
  return DateFormat('dd/MM').format(dt);
}

String _dayDividerLabel(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return 'Hôm nay';
  if (diff == 1) return 'Hôm qua';
  return DateFormat('dd/MM/yyyy').format(dt);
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

  int get _convId => Fmt.toInt(widget.conversation['id']);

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
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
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
    HapticFeedback.lightImpact();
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
            curve: Curves.easeOutCubic,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final meId = ref.watch(authProvider).user?.id;
    final title = widget.conversation['name']?.toString() ?? 'Cuộc trò chuyện';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            XAvatar(name: title, radius: 17),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleMedium),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            tooltip: 'Tải mới',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? XError(message: _error!, onRetry: _load)
                    : _messages.isEmpty
                        ? const XEmpty(
                            icon: LucideIcons.messageSquare,
                            title: 'Hãy bắt đầu cuộc trò chuyện',
                            subtitle: 'Nhập tin nhắn ở khung bên dưới để gửi.',
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                            itemCount: _messages.length,
                            itemBuilder: (_, i) {
                              final m = _messages[i];
                              final mine = Fmt.toInt(m['sender_id']) == meId;
                              final deleted = m['is_deleted'] == true;
                              final msgType = m['message_type']?.toString() ?? 'text';
                              final fileUrl = m['file_url']?.toString();
                              final dt = _parseUtcLocal(m['created_at']?.toString());
                              final prevDt = i > 0 ? _parseUtcLocal(_messages[i - 1]['created_at']?.toString()) : null;
                              final showDateHeader = dt != null &&
                                  (prevDt == null || dt.year != prevDt.year || dt.month != prevDt.month || dt.day != prevDt.day);

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (showDateHeader)
                                    Center(
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(vertical: 10),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: c.subtle,
                                          borderRadius: BorderRadius.circular(Sp.rPill),
                                        ),
                                        child: Text(
                                          _dayDividerLabel(dt),
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.muted),
                                        ),
                                      ),
                                    ),
                                  Align(
                                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                    child: Container(
                                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      decoration: BoxDecoration(
                                        gradient: mine
                                            ? LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: c.primaryGradient,
                                              )
                                            : null,
                                        color: mine ? null : c.surface,
                                        borderRadius: BorderRadius.only(
                                          topLeft: const Radius.circular(18),
                                          topRight: const Radius.circular(18),
                                          bottomLeft: Radius.circular(mine ? 18 : 6),
                                          bottomRight: Radius.circular(mine ? 6 : 18),
                                        ),
                                        border: mine ? null : Border.all(color: c.border.withValues(alpha: 0.85)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: mine ? c.primary.withValues(alpha: 0.18) : c.cardShadow,
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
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
                                                color: mine ? Colors.white.withValues(alpha: 0.75) : c.muted,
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
                                                    Icon(LucideIcons.paperclip, size: 14, color: mine ? Colors.white : c.primary),
                                                    const SizedBox(width: 6),
                                                    Flexible(
                                                      child: Text(
                                                        m['file_name']?.toString() ?? 'Tệp đính kèm',
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.w600,
                                                          color: mine ? Colors.white : c.primary,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            if ((m['content']?.toString() ?? '').isNotEmpty)
                                              Text(
                                                m['content'].toString(),
                                                style: TextStyle(fontSize: 14, height: 1.4, color: mine ? Colors.white : c.text),
                                              ),
                                          ],
                                          const SizedBox(height: 4),
                                          Text(
                                            dt != null ? DateFormat('HH:mm').format(dt) : Fmt.dateTimeVn(m['created_at']?.toString()),
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: mine ? Colors.white.withValues(alpha: 0.72) : c.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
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
                border: Border(top: BorderSide(color: c.border.withValues(alpha: 0.8))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      minLines: 1,
                      maxLines: 4,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Nhập tin nhắn…',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: c.border.withValues(alpha: 0.7)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: c.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PressScale(
                    onTap: _sending ? null : _send,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: c.primaryGradient,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: c.primary.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 3)),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(LucideIcons.send, size: 18, color: Colors.white),
                    ),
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

/// Fetches protected /api/chat/files/* images with JWT Bearer authorization.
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
          return const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.image, size: 15),
              SizedBox(width: 6),
              Text('Không tải được ảnh', style: TextStyle(fontSize: 12)),
            ],
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(snap.data!, fit: BoxFit.cover, width: 210),
        );
      },
    );
  }
}
