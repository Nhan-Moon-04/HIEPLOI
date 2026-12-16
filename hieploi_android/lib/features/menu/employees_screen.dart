import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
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
  String _search = '';
  String _deptFilter = 'all';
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
      final res = await ref.read(apiClientProvider).get(
        '/employees',
        query: {'page': 1, 'page_size': 200},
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

  void _showDetail(Map<String, dynamic> emp, bool hide) {
    final active = emp['is_active'] != false;
    final name = emp['full_name']?.toString() ?? 'Nhân viên';
    final code = emp['employee_code']?.toString() ?? '—';

    showXSheet(
      context,
      title: name,
      subtitle: 'Mã NV: $code',
      trailing: StatusChip(active ? 'Đang làm' : 'Đã nghỉ', tone: active ? Tone.success : Tone.danger, dense: true),
      builder: (ctx) {
        final c = ctx.c;
        final salary = emp['base_salary'];
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
          child: XCard(
            padding: EdgeInsets.zero,
            child: InfoList([
              InfoRow('Mã nhân viên', code, copyable: true),
              InfoRow('Bộ phận', emp['department']?.toString() ?? 'Chưa phân bộ phận'),
              InfoRow('Chức vụ', emp['position']?.toString() ?? '—'),
              InfoRow('Ca mặc định', emp['default_shift_code']?.toString() ?? '—', valueColor: c.primary),
              InfoRow('Điện thoại', emp['phone']?.toString() ?? '—', copyable: true),
              InfoRow('Ngày vào làm', Fmt.dateVn(emp['join_date']?.toString())),
              if (salary != null)
                InfoRow(
                  'Lương cơ bản',
                  hide ? '••••••' : Fmt.vnd(salary),
                  numeric: true,
                  valueColor: c.primary,
                ),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hide = ref.watch(appearanceProvider.select((s) => s.hideAmounts));

    final deptCounts = <String, int>{};
    for (final e in _items) {
      final d = (e['department']?.toString().trim().isNotEmpty == true)
          ? e['department'].toString().trim()
          : 'Khác';
      deptCounts[d] = (deptCounts[d] ?? 0) + 1;
    }
    final sortedDepts = deptCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final q = Fmt.normalize(_search);
    final filtered = _items.where((e) {
      final d = (e['department']?.toString().trim().isNotEmpty == true)
          ? e['department'].toString().trim()
          : 'Khác';
      if (_deptFilter != 'all' && d != _deptFilter) return false;
      if (q.isEmpty) return true;
      final hay = Fmt.normalize('${e['full_name'] ?? ''} ${e['employee_code'] ?? ''} $d ${e['default_shift_code'] ?? ''} ${e['phone'] ?? ''}');
      return hay.contains(q);
    }).toList();

    final activeCount = _items.where((e) => e['is_active'] != false).length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Nhân sự (${_total > 0 ? _total : _items.length})'),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            tooltip: 'Tải lại',
          ),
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
                  decoration: InputDecoration(
                    hintText: 'Tìm mã NV, họ tên, bộ phận, ca…',
                    prefixIcon: const Icon(LucideIcons.search, size: 17),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                            icon: const Icon(LucideIcons.x, size: 16),
                          )
                        : null,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(52), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                XError(message: _error!, onRetry: _load)
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: MetricGrid([
                    MetricTile(
                      label: 'Đang làm việc',
                      value: '$activeCount',
                      sub: 'Tổng ${_items.length} hồ sơ',
                      icon: LucideIcons.userCheck,
                      tone: Tone.success,
                    ),
                    MetricTile(
                      label: 'Bộ phận',
                      value: '${deptCounts.length}',
                      sub: 'Đang lọc: ${filtered.length} NV',
                      icon: LucideIcons.building2,
                      tone: Tone.primary,
                    ),
                  ]),
                ),
                if (sortedDepts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  XFilterChips<String>(
                    options: [
                      ('all', 'Tất cả'),
                      for (final d in sortedDepts) (d.key, d.key),
                    ],
                    selected: _deptFilter,
                    counts: {
                      'all': _items.length,
                      for (final d in sortedDepts) d.key: d.value,
                    },
                    onChanged: (v) => setState(() => _deptFilter = v),
                  ),
                ],
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  const XEmpty(icon: LucideIcons.users, title: 'Không tìm thấy nhân viên')
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        for (final e in filtered) ...[
                          Builder(builder: (_) {
                            final active = e['is_active'] != false;
                            final name = e['full_name']?.toString() ?? '—';
                            final shift = e['default_shift_code']?.toString();
                            return XCard(
                              onTap: () => _showDetail(e, hide),
                              child: Row(
                                children: [
                                  XAvatar(name: name, radius: 20, tone: active ? null : Tone.danger),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Mã ${e['employee_code'] ?? ''} · ${e['department'] ?? 'Chưa phân bộ phận'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12, color: c.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusChip(
                                    (shift != null && shift.isNotEmpty) ? 'Ca $shift' : (active ? 'Đang làm' : 'Nghỉ'),
                                    tone: active ? Tone.primary : Tone.danger,
                                    dense: true,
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
              ],
            ],
          ),
        ),
      ),
    );
  }
}
