import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';

class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  int _total = 0;
  String _search = '';
  String _category = 'all'; // all | create | update | danger
  List<Map<String, dynamic>> _items = [];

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
      final q = _searchCtrl.text.trim();
      final res = await ref.read(apiClientProvider).get(
        '/audit',
        query: {
          'page': 1,
          'page_size': 80,
          if (q.isNotEmpty) 'search': q,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _total = Fmt.toInt(map['total']);
        _items = (map['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Tone _actionTone(String action) => switch (action.toUpperCase()) {
        'DELETE' || 'LOCKOUT' || 'REVOKE' => Tone.danger,
        'LOCK' || 'UNLOCK' || 'RESTORE' || 'RESET_PASSWORD' => Tone.warn,
        'CREATE' || 'LOGIN' || 'BACKUP' => Tone.success,
        _ => Tone.primary,
      };

  String _categoryOf(String action) => switch (action.toUpperCase()) {
        'DELETE' || 'LOCKOUT' || 'REVOKE' => 'danger',
        'CREATE' || 'LOGIN' || 'BACKUP' => 'create',
        _ => 'update',
      };

  String _prettyJson(dynamic data) {
    if (data == null) return '—';
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  void _showDiff(Map<String, dynamic> log) {
    final action = log['action']?.toString() ?? 'LOG';
    final table = log['table_name']?.toString() ?? '';
    final recordId = log['record_id']?.toString() ?? '';

    showXSheet(
      context,
      title: '$table${recordId.isNotEmpty ? ' #$recordId' : ''}',
      subtitle: 'Bởi ${log['changed_by'] ?? '—'} · ${Fmt.dateTimeVn(log['changed_at']?.toString())}',
      trailing: StatusChip(action, tone: _actionTone(action), dense: true),
      expand: true,
      builder: (ctx) {
        final c = ctx.c;
        final notes = log['notes']?.toString() ?? '';
        final beforeStr = log['before_data'] != null ? _prettyJson(log['before_data']) : null;
        final afterStr = log['after_data'] != null ? _prettyJson(log['after_data']) : null;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            if (notes.isNotEmpty) ...[
              XCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ghi chú thao tác', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.muted)),
                    const SizedBox(height: 4),
                    Text(notes, style: TextStyle(fontSize: 13.5, color: c.text)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (beforeStr != null) ...[
              _DiffBlock(
                label: 'Dữ liệu trước thay đổi',
                json: beforeStr,
                color: c.danger,
                bg: c.dangerSoft.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 12),
            ],
            if (afterStr != null)
              _DiffBlock(
                label: 'Dữ liệu sau thay đổi',
                json: afterStr,
                color: c.success,
                bg: c.successSoft.withValues(alpha: 0.45),
              ),
            if (beforeStr == null && afterStr == null && notes.isEmpty)
              const XEmpty(icon: LucideIcons.fileText, title: 'Không có dữ liệu chi tiết bổ sung'),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = Fmt.normalize(_search);
    final searched = _items.where((log) {
      if (q.isEmpty) return true;
      final hay = Fmt.normalize('${log['action'] ?? ''} ${log['table_name'] ?? ''} ${log['changed_by'] ?? ''} ${log['notes'] ?? ''} ${log['record_id'] ?? ''}');
      return hay.contains(q);
    }).toList();

    final createCount = searched.where((l) => _categoryOf(l['action']?.toString() ?? '') == 'create').length;
    final updateCount = searched.where((l) => _categoryOf(l['action']?.toString() ?? '') == 'update').length;
    final dangerCount = searched.where((l) => _categoryOf(l['action']?.toString() ?? '') == 'danger').length;

    final filtered = searched.where((l) {
      if (_category == 'all') return true;
      return _categoryOf(l['action']?.toString() ?? '') == _category;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Nhật ký bảo mật ($_total)'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(LucideIcons.refreshCw, size: 18), tooltip: 'Tải lại'),
          const SizedBox(width: 4),
        ],
      ),
      body: XConstrainedBody(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 36),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Tìm tài khoản, bảng, ghi chú…',
                    prefixIcon: const Icon(LucideIcons.search, size: 17),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                              _load();
                            },
                            icon: const Icon(LucideIcons.x, size: 16),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              XFilterChips<String>(
                options: const [
                  ('all', 'Tất cả'),
                  ('create', 'Tạo / Login'),
                  ('update', 'Sửa / Khóa'),
                  ('danger', 'Xóa / Thu hồi'),
                ],
                selected: _category,
                counts: {
                  'all': searched.length,
                  'create': createCount,
                  'update': updateCount,
                  'danger': dangerCount,
                },
                onChanged: (v) => setState(() => _category = v),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(52), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                XError(message: _error!, onRetry: _load)
              else if (filtered.isEmpty)
                const XEmpty(icon: LucideIcons.shield, title: 'Chưa có bản ghi nhật ký')
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (final log in filtered) ...[
                        Builder(builder: (_) {
                          final action = log['action']?.toString() ?? 'INFO';
                          final tone = _actionTone(action);
                          return XCard(
                            onTap: () => _showDiff(log),
                            accent: tone == Tone.danger ? c.danger : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    StatusChip(action, tone: tone, dense: true),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${log['table_name'] ?? ''} · ${log['changed_by'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.text),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      Fmt.dateTimeVn(log['changed_at']?.toString()),
                                      style: TextStyle(fontSize: 11, color: c.muted),
                                    ),
                                  ],
                                ),
                                if ((log['notes']?.toString() ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 7),
                                  Text(
                                    log['notes'].toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12.5, color: c.textSub, height: 1.35),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 9),
                      ],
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

class _DiffBlock extends StatelessWidget {
  final String label;
  final String json;
  final Color color;
  final Color bg;

  const _DiffBlock({
    required this.label,
    required this.json,
    required this.color,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: color)),
                ),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: json));
                    showSnack(context, 'Đã sao chép JSON');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(LucideIcons.copy, size: 13),
                  label: const Text('Copy', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: color.withValues(alpha: 0.18)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              json,
              style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.text, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
