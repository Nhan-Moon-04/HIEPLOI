import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';
import '../menu/audit_screen.dart';
import '../menu/employees_screen.dart';
import '../menu/overtime_screen.dart';
import '../menu/union_screen.dart';
import '../shell/app_shell.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  String _monthKey = Fmt.monthKey(DateTime.now());
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>> _employees = [];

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
    final user = ref.read(authProvider).user;
    final api = ref.read(apiClientProvider);

    try {
      if (user != null && user.isManager) {
        final results = await Future.wait([
          api.get('/dashboard/stats', query: {'month_key': _monthKey}),
          api.get('/employees', query: {'page': 1, 'page_size': 6}),
        ]);
        final statsMap = Map<String, dynamic>.from(results[0] as Map);
        final empRes = results[1] as Map;
        final empList = ((empRes['items'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (!mounted) return;
        setState(() {
          _stats = statsMap;
          _employees = empList;
          _loading = false;
        });
      } else {
        final res = await api.get('/dashboard/my-stats', query: {'month_key': _monthKey});
        if (!mounted) return;
        setState(() {
          _stats = Map<String, dynamic>.from(res as Map);
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Chào buổi sáng';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final c = context.c;
    final isManager = user?.isManager == true;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Executive Hero App Bar
            SliverToBoxAdapter(
              child: Container(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 14, 16, 18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: c.heroGradient,
                  ),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            (user?.displayName ?? 'H')[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_greeting()}, ${user?.displayName ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${Fmt.roleVn(user?.role)} · Hiệp Lợi HR',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _load,
                          icon: const Icon(LucideIcons.refreshCw, color: Colors.white, size: 19),
                          tooltip: 'Làm mới',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    HLMonthBar(
                      monthKey: _monthKey,
                      onChanged: (mk) {
                        setState(() => _monthKey = mk);
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    HLErrorState(message: _error!, onRetry: _load)
                  else if (isManager)
                    ..._buildAdminContent(context, user!)
                  else
                    ..._buildWorkerContent(context),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildAdminContent(BuildContext context, AuthUser user) {
    final s = _stats ?? {};
    final c = context.c;
    final totalEmp = (s['total_employees'] as num?)?.toInt() ?? 0;
    final totalHours = (s['total_hours'] as num?)?.toDouble() ?? 0;
    final totalRecords = (s['total_attendance_records'] as num?)?.toInt() ?? 0;
    final rate = (s['attendance_rate'] as num?)?.toDouble() ?? 0;
    final warnings = (s['total_warnings'] as num?)?.toInt() ?? 0;

    return [
      GridView.count(
        crossAxisCount: Sp.isTablet(context) ? 4 : 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.28,
        children: [
          HLKpiCard(
            label: 'Nhân viên',
            value: '$totalEmp',
            sub: 'Đang làm việc',
            icon: LucideIcons.users,
            tone: Tone.primary,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmployeesScreen())),
          ),
          HLKpiCard(
            label: 'Tổng giờ công',
            value: Fmt.numStr(totalHours),
            sub: '$totalRecords bản ghi',
            icon: LucideIcons.clock,
            tone: Tone.success,
            onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
          ),
          HLKpiCard(
            label: 'Chuyên cần',
            value: '${Fmt.numStr(rate)}%',
            sub: Fmt.monthLabel(_monthKey),
            icon: LucideIcons.activity,
            tone: Tone.warn,
            onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
          ),
          HLKpiCard(
            label: 'Cảnh báo vắng',
            value: '$warnings',
            sub: 'Nghỉ không phép (N)',
            icon: LucideIcons.triangleAlert,
            tone: warnings > 0 ? Tone.danger : Tone.success,
            onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
          ),
        ],
      ),
      const SizedBox(height: 18),
      const HLSectionTitle('Theo dõi nhanh'),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: Sp.isTablet(context) ? 4 : 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.35,
        children: [
          _QuickTile(
            icon: LucideIcons.users,
            label: 'Danh bạ NV',
            tone: Tone.primary,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmployeesScreen())),
          ),
          _QuickTile(
            icon: LucideIcons.trendingUp,
            label: 'Tăng ca OT',
            tone: Tone.warn,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OvertimeScreen())),
          ),
          _QuickTile(
            icon: LucideIcons.landmark,
            label: 'Công đoàn',
            tone: Tone.success,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnionScreen())),
          ),
          if (user.isAdmin)
            _QuickTile(
              icon: LucideIcons.shieldAlert,
              label: 'Nhật ký Audit',
              tone: Tone.danger,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditScreen())),
            )
          else
            _QuickTile(
              icon: LucideIcons.wallet,
              label: 'Lương & Phép',
              tone: Tone.primary,
              onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.finance,
            ),
        ],
      ),
      const SizedBox(height: 18),
      HLSectionTitle(
        'Nhân sự nổi bật',
        trailing: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmployeesScreen())),
          child: const Text('Xem tất cả'),
        ),
      ),
      const SizedBox(height: 8),
      if (_employees.isEmpty)
        const HLEmptyState(icon: LucideIcons.users, title: 'Chưa có danh sách nhân viên')
      else
        HLCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _employees.length; i++) ...[
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: c.primarySoft,
                    child: Text(
                      (_employees[i]['full_name']?.toString() ?? '?').isNotEmpty
                          ? _employees[i]['full_name'].toString()[0].toUpperCase()
                          : '?',
                      style: TextStyle(color: c.primary, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                  title: Text(
                    _employees[i]['full_name']?.toString() ?? '—',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.text),
                  ),
                  subtitle: Text(
                    '${_employees[i]['employee_code'] ?? ''} · ${_employees[i]['department'] ?? 'Chưa phân bộ phận'}',
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                  trailing: Text(
                    Fmt.compactVnd(_employees[i]['base_salary'] as num?),
                    style: AppTheme.num(size: 13, weight: FontWeight.w700, color: c.primary),
                  ),
                ),
                if (i < _employees.length - 1) Divider(height: 1, color: c.border),
              ],
            ],
          ),
        ),
    ];
  }

  List<Widget> _buildWorkerContent(BuildContext context) {
    final c = context.c;
    final emp = _stats?['employee'] as Map?;
    final att = (_stats?['attendance'] as Map?) ?? {};
    final leave = (_stats?['leave'] as Map?) ?? {};
    final recent = ((_stats?['recent_days'] as List?) ?? []).whereType<Map>().toList();

    final leaveTotal = (leave['total'] as num?)?.toDouble() ?? 12;
    final leaveUsed = (leave['used'] as num?)?.toDouble() ?? 0;
    final leaveRemain = (leave['remaining'] as num?)?.toDouble() ?? 0;

    return [
      if (emp != null) ...[
        HLCard(
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(LucideIcons.idCard, color: c.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(emp['full_name']?.toString() ?? '', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
                    const SizedBox(height: 2),
                    Text(
                      'Mã NV: ${emp['employee_code'] ?? '—'} · ${emp['department'] ?? '—'}',
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ],
                ),
              ),
              HLChip('Vắng: ${att['total_absent'] ?? 0}', tone: ((att['total_absent'] as num?) ?? 0) > 0 ? Tone.danger : Tone.success),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.32,
        children: [
          HLKpiCard(
            label: 'Ngày công',
            value: '${att['total_present'] ?? 0}',
            sub: '/ 26 ngày chuẩn',
            icon: LucideIcons.circleCheck,
            tone: Tone.success,
          ),
          HLKpiCard(
            label: 'Giờ làm',
            value: Fmt.numStr(att['total_hours'] as num?),
            sub: 'Giờ thực tế',
            icon: LucideIcons.clock,
            tone: Tone.primary,
          ),
          HLKpiCard(
            label: 'Tăng ca OT',
            value: Fmt.numStr(att['total_ot'] as num?),
            sub: 'Giờ tăng ca',
            icon: LucideIcons.trendingUp,
            tone: Tone.warn,
          ),
          HLKpiCard(
            label: 'Tiền ăn',
            value: Fmt.compactVnd(att['total_meal_allowance'] as num?),
            sub: 'VNĐ trong tháng',
            icon: LucideIcons.utensils,
            tone: Tone.primary,
          ),
        ],
      ),
      const SizedBox(height: 14),
      HLCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Quỹ phép năm', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.text)),
                HLChip('Còn ${Fmt.numStr(leaveRemain)} / ${Fmt.numStr(leaveTotal)} ngày', tone: Tone.success),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: leaveTotal > 0 ? (leaveUsed / leaveTotal).clamp(0.0, 1.0) : 0,
                minHeight: 8,
                backgroundColor: c.subtle,
                color: c.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text('Đã sử dụng: ${Fmt.numStr(leaveUsed)} ngày', style: TextStyle(fontSize: 12, color: c.muted)),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const HLSectionTitle('Chấm công gần đây'),
      const SizedBox(height: 8),
      if (recent.isEmpty)
        const HLEmptyState(icon: LucideIcons.clock, title: 'Chưa có dữ liệu chấm công tháng này')
      else
        HLCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < recent.length; i++) ...[
                ListTile(
                  dense: true,
                  leading: Icon(LucideIcons.calendarCheck, size: 18, color: c.primary),
                  title: Text(Fmt.dateVn(recent[i]['date']?.toString()), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.text)),
                  subtitle: Text(
                    'Vào: ${recent[i]['check_in'] ?? '—'}  ·  Ra: ${recent[i]['check_out'] ?? '—'}',
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                  trailing: Text(
                    '${Fmt.numStr(recent[i]['hours'] as num?)}h',
                    style: AppTheme.num(size: 13.5, weight: FontWeight.w800, color: c.success),
                  ),
                ),
                if (i < recent.length - 1) Divider(height: 1, color: c.border),
              ],
            ],
          ),
        ),
    ];
  }
}

class _QuickTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Tone tone;
  final VoidCallback onTap;

  const _QuickTile({
    required this.icon,
    required this.label,
    required this.tone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = context.toneColor(tone);
    final soft = context.toneSoft(tone);

    return HLCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.text),
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 15, color: c.muted),
        ],
      ),
    );
  }
}
