import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';

class OvertimeScreen extends ConsumerStatefulWidget {
  const OvertimeScreen({super.key});

  @override
  ConsumerState<OvertimeScreen> createState() => _OvertimeScreenState();
}

class _OvertimeScreenState extends ConsumerState<OvertimeScreen> {
  final _searchCtrl = TextEditingController();
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _search = '';
  String _filter = 'all'; // all | sunday | holiday
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _rows = [];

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
      final res = await ref.read(apiClientProvider).get('/overtime', query: {'month_key': _monthKey});
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      final rows = (map['rows'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((r) => Fmt.toDouble(r['total_ot_hours']) > 0)
          .toList()
        ..sort((a, b) => Fmt.toDouble(b['total_ot_hours']).compareTo(Fmt.toDouble(a['total_ot_hours'])));
      setState(() {
        _summary = Map<String, dynamic>.from(map['summary'] as Map? ?? const {});
        _rows = rows;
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

  void _openDetail(Map<String, dynamic> r) {
    final name = r['full_name']?.toString() ?? 'Nhân viên';
    final code = r['employee_code']?.toString() ?? '';
    final dept = r['department']?.toString() ?? 'Chưa phân bộ phận';
    final normal = Fmt.toDouble(r['total_ot_normal']);
    final sunday = Fmt.toDouble(r['total_ot_sunday']);
    final holiday = Fmt.toDouble(r['total_ot_holiday']);
    final total = Fmt.toDouble(r['total_ot_hours']);

    showXSheet(
      context,
      title: name,
      subtitle: 'Mã $code · $dept · ${Fmt.monthLabel(_monthKey)}',
      trailing: StatusChip('${Fmt.numStr(total)}h', tone: Tone.primary, dense: true),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
        child: XCard(
          padding: EdgeInsets.zero,
          child: InfoList([
            InfoRow('OT ngày thường (×1.5)', '${Fmt.numStr(normal)} giờ', numeric: true, valueColor: ctx.c.primary),
            InfoRow('OT Chủ nhật (×2.0)', '${Fmt.numStr(sunday)} giờ', numeric: true, valueColor: sunday > 0 ? ctx.c.warn : null),
            InfoRow('OT ngày Lễ (×3.0)', '${Fmt.numStr(holiday)} giờ', numeric: true, valueColor: holiday > 0 ? ctx.c.danger : null),
            InfoRow('Tổng giờ tăng ca', '${Fmt.numStr(total)} giờ', numeric: true, valueColor: ctx.c.success),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = Fmt.normalize(_search);
    final searched = _rows.where((r) {
      if (q.isEmpty) return true;
      return Fmt.normalize('${r['full_name'] ?? ''} ${r['employee_code'] ?? ''} ${r['department'] ?? ''}').contains(q);
    }).toList();

    final sunCount = searched.where((r) => Fmt.toDouble(r['total_ot_sunday']) > 0).length;
    final holCount = searched.where((r) => Fmt.toDouble(r['total_ot_holiday']) > 0).length;

    final filtered = searched.where((r) {
      return switch (_filter) {
        'sunday' => Fmt.toDouble(r['total_ot_sunday']) > 0,
        'holiday' => Fmt.toDouble(r['total_ot_holiday']) > 0,
        _ => true,
      };
    }).toList();

    final sumTotal = Fmt.toDouble(_summary['total_ot_hours']);
    final sumNormal = Fmt.toDouble(_summary['total_ot_normal']);
    final sumSunday = Fmt.toDouble(_summary['total_ot_sunday']);
    final sumHoliday = Fmt.toDouble(_summary['total_ot_holiday']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Theo dõi tăng ca (OT)'),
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
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 36),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        HLMonthBar(
                          monthKey: _monthKey,
                          onChanged: (m) {
                            setState(() => _monthKey = m);
                            _load();
                          },
                        ),
                        const Spacer(),
                        StatusChip(
                          '${Fmt.toInt(_summary['employees_with_ot'], _rows.length)} NV có OT',
                          tone: Tone.primary,
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Tìm mã NV, họ tên, bộ phận…',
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
                  ],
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
                      label: 'Tổng giờ OT',
                      value: '${Fmt.numStr(sumTotal)}h',
                      sub: '${Fmt.toInt(_summary['employees_with_ot'], _rows.length)} nhân sự',
                      icon: LucideIcons.zap,
                      tone: Tone.primary,
                    ),
                    MetricTile(
                      label: 'OT Thường (×1.5)',
                      value: '${Fmt.numStr(sumNormal)}h',
                      sub: 'Ngày làm việc',
                      icon: LucideIcons.clock,
                      tone: Tone.success,
                    ),
                    MetricTile(
                      label: 'OT Chủ nhật (×2)',
                      value: '${Fmt.numStr(sumSunday)}h',
                      sub: '$sunCount người',
                      icon: LucideIcons.sun,
                      tone: Tone.warn,
                    ),
                    MetricTile(
                      label: 'OT Lễ (×3)',
                      value: '${Fmt.numStr(sumHoliday)}h',
                      sub: '$holCount người',
                      icon: LucideIcons.sparkles,
                      tone: Tone.danger,
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                XFilterChips<String>(
                  options: const [
                    ('all', 'Tất cả có OT'),
                    ('sunday', 'Có OT CN'),
                    ('holiday', 'Có OT Lễ'),
                  ],
                  selected: _filter,
                  counts: {'all': searched.length, 'sunday': sunCount, 'holiday': holCount},
                  onChanged: (v) => setState(() => _filter = v),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  const XEmpty(
                    icon: LucideIcons.clock,
                    title: 'Chưa phát sinh giờ tăng ca',
                    subtitle: 'Không có nhân sự tăng ca phù hợp điều kiện lọc.',
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        for (final r in filtered) ...[
                          Builder(builder: (_) {
                            final name = r['full_name']?.toString() ?? '—';
                            final normal = Fmt.toDouble(r['total_ot_normal']);
                            final sunday = Fmt.toDouble(r['total_ot_sunday']);
                            final holiday = Fmt.toDouble(r['total_ot_holiday']);
                            final total = Fmt.toDouble(r['total_ot_hours']);
                            return XCard(
                              onTap: () => _openDetail(r),
                              child: Row(
                                children: [
                                  XAvatar(name: name, radius: 19),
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
                                          'Mã ${r['employee_code'] ?? ''} · ${r['department'] ?? 'Chưa phân bộ phận'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 11.5, color: c.muted),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            if (normal > 0) StatusChip('Thường ${Fmt.numStr(normal)}h', tone: Tone.neutral, dense: true),
                                            if (sunday > 0) StatusChip('CN ${Fmt.numStr(sunday)}h', tone: Tone.warn, dense: true),
                                            if (holiday > 0) StatusChip('Lễ ${Fmt.numStr(holiday)}h', tone: Tone.danger, dense: true),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: c.primarySoft,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Text(
                                      '${Fmt.numStr(total)}h',
                                      style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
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
              ],
            ],
          ),
        ),
      ),
    );
  }
}
