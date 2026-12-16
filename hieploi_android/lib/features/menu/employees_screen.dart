import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';

class EmployeesScreen extends ConsumerStatefulWidget {
  const EmployeesScreen({super.key});

  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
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
        '/employees',
        query: {
          'page': 1,
          'page_size': 100,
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

  void _showDetail(Map<String, dynamic> emp) {
    final c = context.c;
    final active = emp['is_active'] != false;
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(emp['full_name']?.toString() ?? '—',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text)),
                      const SizedBox(height: 2),
                      Text('Mã NV: ${emp['employee_code'] ?? '—'}', style: TextStyle(fontSize: 13, color: c.muted)),
                    ],
                  ),
                ),
                HLChip(active ? 'Đang làm việc' : 'Đã nghỉ việc', tone: active ? Tone.success : Tone.danger),
              ],
            ),
            const SizedBox(height: 14),
            _infoRow(c, 'Bộ phận', emp['department']?.toString() ?? '—'),
            _infoRow(c, 'Chức vụ', emp['position']?.toString() ?? '—'),
            _infoRow(c, 'Ca mặc định', emp['default_shift_code']?.toString() ?? '—'),
            _infoRow(c, 'Điện thoại', emp['phone']?.toString() ?? '—'),
            _infoRow(c, 'Ngày vào làm', Fmt.dateVn(emp['join_date']?.toString())),
            if (emp['base_salary'] != null)
              _infoRow(c, 'Lương cơ bản', Fmt.vnd(emp['base_salary'] as num?)),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(HLColors c, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(fontSize: 13, color: c.muted)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.text)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: Text('Nhân sự ($_total)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Tìm theo mã NV, họ tên, bộ phận...',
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
                          ? ListView(children: const [SizedBox(height: 60), HLEmptyState(icon: LucideIcons.users, title: 'Không tìm thấy nhân viên')])
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                              itemCount: _items.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final e = _items[i];
                                final active = e['is_active'] != false;
                                return HLCard(
                                  onTap: () => _showDetail(e),
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 19,
                                        backgroundColor: active ? c.primarySoft : c.dangerSoft,
                                        child: Text(
                                          (e['full_name']?.toString() ?? 'N').substring(0, 1).toUpperCase(),
                                          style: TextStyle(fontWeight: FontWeight.w800, color: active ? c.primary : c.danger),
                                        ),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(e['full_name']?.toString() ?? '—',
                                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${e['employee_code'] ?? ''} · ${e['department'] ?? 'Chưa phân bộ phận'}',
                                              style: TextStyle(fontSize: 12, color: c.muted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      HLChip(e['default_shift_code']?.toString() ?? (active ? 'Active' : 'Nghỉ'),
                                          tone: active ? Tone.primary : Tone.danger),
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
