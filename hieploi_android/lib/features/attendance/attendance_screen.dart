import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _search = '';
  bool _loading = true;
  bool _isLocked = false;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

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
      final res = await ref.read(apiClientProvider).get('/attendance', query: {
        'month_key': _monthKey,
        if (_search.trim().isNotEmpty) 'search': _search.trim(),
      });
      final map = Map<String, dynamic>.from(res as Map);
      final rows = ((map['rows'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _isLocked = map['is_locked'] == true;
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

  Tone _statusTone(String status) => switch (status.toLowerCase()) {
        'full' || 'night' => Tone.success,
        'late' || 'early_leave' || 'half' || 'short' || 'forgot' => Tone.warn,
        'absent' || 'n' => Tone.danger,
        'holiday' || 'leave' => Tone.primary,
        _ => Tone.neutral,
      };

  String _statusLabel(String status) => switch (status.toLowerCase()) {
        'full' => 'Đủ công',
        'night' => 'Ca đêm',
        'late' => 'Đi muộn',
        'early_leave' => 'Về sớm',
        'half' || 'short' => 'Nửa ngày',
        'absent' => 'Vắng',
        'holiday' => 'Nghỉ lễ',
        'off' => 'OFF',
        'leave' => 'Phép',
        'forgot' => 'Thiếu quẹt',
        _ => '—',
      };

  void _openDaysSheet(Map<String, dynamic> row) {
    final days = ((row['days'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final c = ctx.c;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row['full_name']?.toString() ?? '', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                          Text(
                            'Mã ${row['employee_code'] ?? ''} · ${row['department'] ?? '—'} · ${Fmt.monthLabel(_monthKey)}',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    HLChip('Ca ${row['default_shift_code'] ?? '—'}', tone: Tone.primary),
                  ],
                ),
              ),
              Divider(height: 1, color: c.border),
              Expanded(
                child: ListView.separated(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  itemCount: days.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final d = days[i];
                    final status = d['status']?.toString() ?? 'no_data';
                    final cin = d['check_in']?.toString();
                    final cout = d['check_out']?.toString();
                    final hrs = (d['actual_hours'] as num?)?.toDouble() ?? 0;
                    final ot = (d['ot_hours'] as num?)?.toDouble() ?? 0;
                    final meal = (d['meal_allowance'] as num?)?.toDouble() ?? 0;
                    return HLCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color: d['is_sunday'] == true || d['is_holiday'] == true ? c.dangerSoft : c.subtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              children: [
                                Text('${d['day'] ?? ''}', style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.text)),
                                Text('${d['dow'] ?? ''}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c.muted)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text('Ca ${d['shift_code'] ?? '—'}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.text)),
                                    const SizedBox(width: 6),
                                    HLChip(_statusLabel(status), tone: _statusTone(status)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Vào: ${cin ?? '—'}  ·  Ra: ${cout ?? '—'}',
                                  style: TextStyle(fontSize: 12, color: c.textSub),
                                ),
                                if (ot > 0 || meal > 0)
                                  Text(
                                    'OT: ${Fmt.numStr(ot)}h  ·  Tiền ăn: ${Fmt.vnd(meal)}',
                                    style: TextStyle(fontSize: 11.5, color: c.muted),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            hrs > 0 ? '${Fmt.numStr(hrs)}h' : '—',
                            style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final isManager = ref.watch(authProvider).user?.isManager == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chấm công'),
        actions: [
          if (_isLocked)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(child: HLChip('Đã chốt sổ', tone: Tone.warn)),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    HLMonthBar(
                      monthKey: _monthKey,
                      isLocked: _isLocked,
                      onChanged: (mk) {
                        setState(() => _monthKey = mk);
                        _load();
                      },
                    ),
                    Text(
                      '${_rows.length} nhân viên',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.muted),
                    ),
                  ],
                ),
                if (isManager) ...[
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Tìm mã NV hoặc họ tên…',
                      prefixIcon: Icon(LucideIcons.search, size: 17),
                    ),
                    onSubmitted: (v) {
                      _search = v;
                      _load();
                    },
                    onChanged: (v) {
                      _search = v;
                      if (v.isEmpty) _load();
                    },
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? HLErrorState(message: _error!, onRetry: _load)
                      : _rows.isEmpty
                          ? const HLEmptyState(icon: LucideIcons.clock, title: 'Chưa có dữ liệu chấm công')
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 108),
                              itemCount: _rows.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final r = _rows[i];
                                final sum = (r['summary'] as Map?) ?? {};
                                final present = sum['present'] ?? sum['work_days'] ?? 0;
                                final absent = sum['absent'] ?? sum['absent_days'] ?? 0;
                                final ot = sum['ot_hours'] ?? sum['total_ot'] ?? 0;
                                return HLCard(
                                  onTap: () => _openDaysSheet(r),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  r['full_name']?.toString() ?? '—',
                                                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.text),
                                                ),
                                                Text(
                                                  'Mã ${r['employee_code'] ?? ''} · ${r['department'] ?? 'Chưa phân bộ phận'} · Ca ${r['default_shift_code'] ?? '—'}',
                                                  style: TextStyle(fontSize: 12, color: c.muted),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          HLChip('Đi làm: $present ngày', tone: Tone.success),
                                          HLChip('OT: ${Fmt.numStr(ot as num?)}h', tone: Tone.primary),
                                          if ((absent as num? ?? 0) > 0)
                                            HLChip('Vắng: $absent', tone: Tone.danger),
                                        ],
                                      ),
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
