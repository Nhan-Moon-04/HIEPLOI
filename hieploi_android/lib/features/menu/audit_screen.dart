import 'dart:convert';
import 'package:flutter/material.dart';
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
          'page_size': 60,
          if (q.isNotEmpty) 'search': q,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _total = (map['total'] as num?)?.toInt() ?? 0;
        _items = (map['items'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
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

  String _prettyJson(dynamic data) {
    if (data == null) return '—';
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  void _showDiff(Map<String, dynamic> log) {
    final c = context.c;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            Row(
              children: [
                HLChip(log['action']?.toString() ?? 'LOG', tone: _actionTone(log['action']?.toString() ?? '')),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${log['table_name'] ?? ''} #${log['record_id'] ?? ''}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Thực hiện bởi: ${log['changed_by'] ?? '—'} · ${Fmt.dateTimeVn(log['changed_at']?.toString())}',
              style: TextStyle(fontSize: 12.5, color: c.muted),
            ),
            if ((log['notes']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              HLCard(
                padding: const EdgeInsets.all(12),
                child: Text(log['notes'].toString(), style: TextStyle(fontSize: 13, color: c.text)),
              ),
            ],
            if (log['before_data'] != null) ...[
              const SizedBox(height: 12),
              Text('Dữ liệu trước thay đổi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: c.danger)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
                child: SelectableText(
                  _prettyJson(log['before_data']),
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.textSub),
                ),
              ),
            ],
            if (log['after_data'] != null) ...[
              const SizedBox(height: 12),
              Text('Dữ liệu sau thay đổi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: c.success)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.border)),
                child: SelectableText(
                  _prettyJson(log['after_data']),
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.textSub),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: Text('Nhật ký bảo mật ($_total)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Tìm tài khoản, ghi chú, mã bản ghi...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchCtrl.clear();
                    _load();
                  },
                  icon: const Icon(LucideIcons.x, size: 16),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ListView(children: [const SizedBox(height: 60), HLErrorState(message: _error!, onRetry: _load)])
                      : _items.isEmpty
                          ? ListView(children: const [SizedBox(height: 60), HLEmptyState(icon: LucideIcons.shield, title: 'Chưa có bản ghi nhật ký')])
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                              itemCount: _items.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final log = _items[i];
                                final action = log['action']?.toString() ?? 'INFO';
                                return HLCard(
                                  onTap: () => _showDiff(log),
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          HLChip(action, tone: _actionTone(action)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '${log['table_name'] ?? ''} · ${log['changed_by'] ?? ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.text),
                                            ),
                                          ),
                                          Text(
                                            Fmt.dateTimeVn(log['changed_at']?.toString()),
                                            style: TextStyle(fontSize: 11, color: c.muted),
                                          ),
                                        ],
                                      ),
                                      if ((log['notes']?.toString() ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          log['notes'].toString(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12.5, color: c.textSub),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
