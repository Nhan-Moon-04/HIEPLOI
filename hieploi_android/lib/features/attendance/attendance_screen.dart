import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  final _searchCtrl = TextEditingController();
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _search = '';
  String _filter = 'all';
  bool _loading = true;
  bool _isLocked = false;
  String? _error;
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
      final res = await ref.read(apiClientProvider).get(
        '/attendance',
        query: {'month_key': _monthKey},
      );
      final map = Map<String, dynamic>.from(res as Map);
      final rows = ((map['rows'] as List?) ?? const [])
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

  Map<String, dynamic> _summaryOf(Map<String, dynamic> row) {
    final raw = row['summary'];
    return raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  int _presentOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toInt(s['total_present'] ?? s['present'] ?? s['work_days']);
  }

  int _absentOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toInt(s['total_absent'] ?? s['absent'] ?? s['absent_days']);
  }

  int _forgotOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toInt(s['total_forgot_scan'] ?? s['forgot_scan']);
  }

  int _earlyOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toInt(s['total_early_leave'] ?? s['early_leave']);
  }

  double _otOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toDouble(s['total_ot'] ?? s['ot_hours']);
  }

  double _hoursOf(Map<String, dynamic> row) {
    final s = _summaryOf(row);
    return Fmt.toDouble(s['total_hours'] ?? s['actual_hours']);
  }

  Tone _statusTone(String status) => switch (status.toLowerCase()) {
        'full' || 'night' => Tone.success,
        'late' || 'early_leave' || 'half' || 'short' || 'forgot' || 'forgot_scan' => Tone.warn,
        'absent' || 'n' => Tone.danger,
        'holiday' || 'leave' || 'paid_leave' => Tone.primary,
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
        'off' => 'Nghỉ tuần',
        'leave' || 'paid_leave' => 'Phép năm',
        'forgot' || 'forgot_scan' => 'Thiếu quẹt',
        _ => '—',
      };

  void _openDaysSheet(Map<String, dynamic> row) {
    final days = ((row['days'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final hideAmounts = ref.read(appearanceProvider).hideAmounts;
    final name = row['full_name']?.toString() ?? 'Nhân viên';
    final code = row['employee_code']?.toString() ?? '';
    final dept = row['department']?.toString() ?? 'Chưa phân bộ phận';
    final shift = row['default_shift_code']?.toString() ?? '—';

    final present = _presentOf(row);
    final absent = _absentOf(row);
    final forgot = _forgotOf(row);
    final ot = _otOf(row);
    final hours = _hoursOf(row);

    showXSheet(
      context,
      title: name,
      subtitle: 'Mã $code · $dept · ${Fmt.monthLabel(_monthKey)}',
      trailing: StatusChip('Ca $shift', tone: Tone.primary, dense: true),
      expand: true,
      builder: (ctx) {
        final c = ctx.c;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusChip('Đi làm: $present ngày', tone: Tone.success, icon: LucideIcons.circleCheck, dense: true),
                  StatusChip('Giờ làm: ${Fmt.numStr(hours)}h', tone: Tone.neutral, icon: LucideIcons.clock, dense: true),
                  if (ot > 0) StatusChip('OT: ${Fmt.numStr(ot)}h', tone: Tone.primary, icon: LucideIcons.zap, dense: true),
                  if (forgot > 0) StatusChip('Thiếu quẹt: $forgot', tone: Tone.warn, icon: LucideIcons.triangleAlert, dense: true),
                  if (absent > 0) StatusChip('Vắng: $absent', tone: Tone.danger, icon: LucideIcons.circleAlert, dense: true),
                ],
              ),
            ),
            Expanded(
              child: days.isEmpty
                  ? const XEmpty(
                      icon: LucideIcons.calendar,
                      title: 'Chưa có chi tiết từng ngày',
                      subtitle: 'Dữ liệu bảng công tháng này chưa được nhập.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                      itemCount: days.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final d = days[i];
                        final status = d['status']?.toString() ?? 'no_data';
                        final cin = d['check_in']?.toString();
                        final cout = d['check_out']?.toString();
                        final hrs = Fmt.toDouble(d['actual_hours']);
                        final dayOt = Fmt.toDouble(d['ot_hours']);
                        final meal = Fmt.toDouble(d['meal_allowance']);
                        final isRed = d['is_sunday'] == true || d['is_holiday'] == true;
                        final dayShift = d['shift_code']?.toString() ?? '—';

                        return XCard(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                decoration: BoxDecoration(
                                  color: isRed ? c.dangerSoft : c.subtle,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      '${d['day'] ?? ''}',
                                      style: AppTheme.num(
                                        size: 14.5,
                                        weight: FontWeight.w800,
                                        color: isRed ? c.danger : c.text,
                                      ),
                                    ),
                                    Text(
                                      '${d['dow'] ?? ''}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: isRed ? c.danger : c.muted,
                                      ),
                                    ),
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
                                        Text(
                                          'Ca $dayShift',
                                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.text),
                                        ),
                                        const SizedBox(width: 6),
                                        StatusChip(_statusLabel(status), tone: _statusTone(status), dense: true),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Icon(LucideIcons.logIn, size: 12, color: c.muted),
                                        const SizedBox(width: 4),
                                        Text(
                                          (cin != null && cin.isNotEmpty) ? cin : '—',
                                          style: AppTheme.num(size: 12, weight: FontWeight.w600, color: c.textSub),
                                        ),
                                        const SizedBox(width: 12),
                                        Icon(LucideIcons.logOut, size: 12, color: c.muted),
                                        const SizedBox(width: 4),
                                        Text(
                                          (cout != null && cout.isNotEmpty) ? cout : '—',
                                          style: AppTheme.num(size: 12, weight: FontWeight.w600, color: c.textSub),
                                        ),
                                      ],
                                    ),
                                    if (dayOt > 0 || meal > 0) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        [
                                          if (dayOt > 0) 'OT ${Fmt.numStr(dayOt)}h',
                                          if (meal > 0) 'Tiền ăn ${hideAmounts ? '••••••' : Fmt.vnd(meal)}',
                                        ].join(' · '),
                                        style: TextStyle(fontSize: 11.5, color: c.muted, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: hrs > 0 ? c.primarySoft : c.subtle,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  hrs > 0 ? '${Fmt.numStr(hrs)}h' : '—',
                                  style: AppTheme.num(
                                    size: 13.5,
                                    weight: FontWeight.w800,
                                    color: hrs > 0 ? c.primary : c.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManager = ref.watch(authProvider).user?.isManager == true;

    final queryNorm = Fmt.normalize(_search);
    final searched = _rows.where((r) {
      if (queryNorm.isEmpty) return true;
      final hay = Fmt.normalize(
        '${r['full_name'] ?? ''} ${r['employee_code'] ?? ''} ${r['department'] ?? ''} ${r['default_shift_code'] ?? ''}',
      );
      return hay.contains(queryNorm);
    }).toList();

    final forgotCount = searched.where((r) => _forgotOf(r) > 0).length;
    final absentCount = searched.where((r) => _absentOf(r) > 0).length;
    final otCount = searched.where((r) => _otOf(r) > 0).length;

    final filtered = searched.where((r) {
      return switch (_filter) {
        'forgot' => _forgotOf(r) > 0,
        'absent' => _absentOf(r) > 0,
        'ot' => _otOf(r) > 0,
        _ => true,
      };
    }).toList();

    final totalPresent = _rows.fold<int>(0, (s, r) => s + _presentOf(r));
    final totalForgot = _rows.fold<int>(0, (s, r) => s + _forgotOf(r));
    final totalAbsent = _rows.fold<int>(0, (s, r) => s + _absentOf(r));
    final totalOt = _rows.fold<double>(0, (s, r) => s + _otOf(r));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chấm công'),
        actions: [
          if (_isLocked)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Center(child: StatusChip('Đã chốt sổ', tone: Tone.warn, icon: LucideIcons.lock, dense: true)),
            ),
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
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 124),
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
                          isLocked: _isLocked,
                          onChanged: (mk) {
                            setState(() => _monthKey = mk);
                            _load();
                          },
                        ),
                        const Spacer(),
                        StatusChip(
                          '${filtered.length}/${_rows.length} NV',
                          tone: Tone.neutral,
                          icon: LucideIcons.users,
                          dense: true,
                        ),
                      ],
                    ),
                    if (isManager) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'Tìm mã NV, họ tên, bộ phận, ca…',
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
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(52), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                XError(message: _error!, onRetry: _load)
              else if (_rows.isEmpty)
                XEmpty(
                  icon: LucideIcons.clock,
                  title: 'Chưa có dữ liệu chấm công',
                  subtitle: 'Tháng ${Fmt.monthLabel(_monthKey)} chưa có bảng chấm công nào.',
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: MetricGrid([
                    MetricTile(
                      label: 'Tổng công',
                      value: '$totalPresent',
                      sub: '${_rows.length} nhân sự',
                      icon: LucideIcons.calendarCheck,
                      tone: Tone.success,
                    ),
                    MetricTile(
                      label: 'Tổng tăng ca',
                      value: '${Fmt.numStr(totalOt)}h',
                      sub: '$otCount người có OT',
                      icon: LucideIcons.zap,
                      tone: Tone.primary,
                    ),
                    MetricTile(
                      label: 'Quên quẹt',
                      value: '$totalForgot',
                      sub: '$forgotCount nhân sự',
                      icon: LucideIcons.triangleAlert,
                      tone: totalForgot > 0 ? Tone.warn : Tone.neutral,
                      onTap: () => setState(() => _filter = _filter == 'forgot' ? 'all' : 'forgot'),
                    ),
                    MetricTile(
                      label: 'Ngày vắng',
                      value: '$totalAbsent',
                      sub: '$absentCount nhân sự',
                      icon: LucideIcons.userX,
                      tone: totalAbsent > 0 ? Tone.danger : Tone.neutral,
                      onTap: () => setState(() => _filter = _filter == 'absent' ? 'all' : 'absent'),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                XFilterChips<String>(
                  options: const [
                    ('all', 'Tất cả'),
                    ('forgot', 'Quên quẹt'),
                    ('absent', 'Có vắng'),
                    ('ot', 'Có OT'),
                  ],
                  selected: _filter,
                  counts: {
                    'all': searched.length,
                    'forgot': forgotCount,
                    'absent': absentCount,
                    'ot': otCount,
                  },
                  onChanged: (v) => setState(() => _filter = v),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  XEmpty(
                    icon: LucideIcons.searchX,
                    title: 'Không có nhân sự phù hợp',
                    subtitle: 'Thử đổi bộ lọc hoặc từ khóa tìm kiếm.',
                    action: OutlinedButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _search = '';
                          _filter = 'all';
                        });
                      },
                      child: const Text('Đặt lại bộ lọc'),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        for (final r in filtered) ...[
                          _AttendanceRowCard(
                            row: r,
                            present: _presentOf(r),
                            absent: _absentOf(r),
                            forgot: _forgotOf(r),
                            early: _earlyOf(r),
                            ot: _otOf(r),
                            hours: _hoursOf(r),
                            onTap: () => _openDaysSheet(r),
                          ),
                          const SizedBox(height: 10),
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

class _AttendanceRowCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final int present;
  final int absent;
  final int forgot;
  final int early;
  final double ot;
  final double hours;
  final VoidCallback onTap;

  const _AttendanceRowCard({
    required this.row,
    required this.present,
    required this.absent,
    required this.forgot,
    required this.early,
    required this.ot,
    required this.hours,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final name = row['full_name']?.toString() ?? '—';
    final code = row['employee_code']?.toString() ?? '';
    final dept = row['department']?.toString() ?? 'Chưa phân bộ phận';
    final shift = row['default_shift_code']?.toString() ?? '—';

    return XCard(
      onTap: onTap,
      accent: absent > 0 ? c.danger : (forgot > 0 ? c.warn : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              XAvatar(name: name, radius: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Mã $code · $dept',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip('Ca $shift', tone: Tone.primary, dense: true),
              const SizedBox(width: 4),
              Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              StatusChip('Đi làm: $present ngày', tone: present > 0 ? Tone.success : Tone.neutral, dense: true),
              if (hours > 0) StatusChip('${Fmt.numStr(hours)}h', tone: Tone.neutral, dense: true),
              if (ot > 0) StatusChip('OT: ${Fmt.numStr(ot)}h', tone: Tone.primary, dense: true),
              if (forgot > 0) StatusChip('Quên quẹt: $forgot', tone: Tone.warn, dense: true),
              if (early > 0) StatusChip('Về sớm: $early', tone: Tone.warn, dense: true),
              if (absent > 0) StatusChip('Vắng: $absent', tone: Tone.danger, dense: true),
            ],
          ),
        ],
      ),
    );
  }
}
