import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_header_backdrop.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';
import '../menu/appearance_screen.dart';
import '../menu/audit_screen.dart';
import '../menu/employees_screen.dart';
import '../menu/overtime_screen.dart';
import '../menu/union_screen.dart';
import '../shell/app_shell.dart';

class _AdminDashData {
  final int activeEmployees;
  final int totalWorkDays;
  final int totalNightShifts;
  final double totalMealMoney;
  final double totalNightMoney;
  final double totalOtHours;
  final int totalAbsent;
  final int totalForgotScan;
  final double totalBaseSalary;
  final bool isLocked;
  final Map<String, int> deptCounts;
  final List<Map<String, dynamic>> topEmployees;

  const _AdminDashData({
    this.activeEmployees = 0,
    this.totalWorkDays = 0,
    this.totalNightShifts = 0,
    this.totalMealMoney = 0,
    this.totalNightMoney = 0,
    this.totalOtHours = 0,
    this.totalAbsent = 0,
    this.totalForgotScan = 0,
    this.totalBaseSalary = 0,
    this.isLocked = false,
    this.deptCounts = const {},
    this.topEmployees = const [],
  });

  double get totalAllowance => totalMealMoney + totalNightMoney;
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<double> _pinnedOpacity = ValueNotifier<double>(0);
  String _monthKey = Fmt.monthKey(DateTime.now());
  bool _loading = true;
  String? _error;
  _AdminDashData _adminData = const _AdminDashData();
  Map<String, dynamic>? _workerData;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final t = ((_scroll.offset - 92) / 60).clamp(0.0, 1.0);
    if ((t - _pinnedOpacity.value).abs() > 0.015) {
      _pinnedOpacity.value = t;
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _pinnedOpacity.dispose();
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Chào buổi sáng';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  (String, String) _monthBounds(String mk) {
    final parts = mk.split('-');
    final y = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? DateTime.now().year;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? DateTime.now().month;
    final lastDay = DateTime(y, m + 1, 0).day;
    final mm = m.toString().padLeft(2, '0');
    return ('$y-$mm-01', '$y-$mm-${lastDay.toString().padLeft(2, '0')}');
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
        final (startDate, endDate) = _monthBounds(_monthKey);
        Future<Map<String, dynamic>?> safeGet(String path, Map<String, dynamic> q) async {
          try {
            final res = await api.get(path, query: q);
            if (res is Map) return Map<String, dynamic>.from(res);
          } catch (_) {}
          return null;
        }

        final results = await Future.wait<Map<String, dynamic>?>([
          safeGet('/dashboard/stats', {'month_key': _monthKey}),
          safeGet('/employees', {'page': 1, 'page_size': 200}),
          safeGet('/meal-allowance', {'start_date': startDate, 'end_date': endDate}),
          safeGet('/attendance', {'month_key': _monthKey}),
        ]);

        final statsMap = results[0];
        final empRes = results[1];
        final mealRes = results[2];
        final attRes = results[3];

        if (statsMap == null && empRes == null && mealRes == null && attRes == null) {
          throw Exception('Không thể kết nối máy chủ Hiệp Lợi HR.');
        }

        final empItems = ((empRes?['items'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        final deptMap = <String, int>{};
        double totalBase = 0;
        for (final e in empItems) {
          if (e['is_active'] == false) continue;
          final d = (e['department']?.toString().trim().isNotEmpty == true)
              ? e['department'].toString().trim()
              : 'Chưa phân bộ phận';
          deptMap[d] = (deptMap[d] ?? 0) + 1;
          totalBase += Fmt.toDouble(e['base_salary']);
        }

        final attRows = ((attRes?['rows'] as List?) ?? const []).whereType<Map>().toList();
        int attPresent = 0;
        int attAbsent = 0;
        int attForgot = 0;
        double attOt = 0;
        double attNightMoney = 0;
        for (final r in attRows) {
          final sum = r['summary'] is Map ? r['summary'] as Map : const {};
          attPresent += Fmt.toInt(sum['total_present']);
          attAbsent += Fmt.toInt(sum['total_absent']);
          attForgot += Fmt.toInt(sum['total_forgot_scan']);
          attOt += Fmt.toDouble(sum['total_ot']);
          attNightMoney += Fmt.toDouble(sum['total_night_allowance']);
        }

        final mealSum = mealRes?['summary'] is Map ? mealRes!['summary'] as Map : const {};
        final mealWorkDays = Fmt.toInt(mealSum['total_work_days']);
        final mealNightShifts = Fmt.toInt(mealSum['total_night_shifts']);
        final mealMoney = Fmt.toDouble(mealSum['total_meal']);
        final nightRate = Fmt.toDouble(mealSum['night_allowance'], 100000);
        final effectiveNightMoney = attNightMoney > 0 ? attNightMoney : mealNightShifts * nightRate;

        final activeEmpCount = Fmt.toInt(
          statsMap?['total_employees'],
          empItems.where((e) => e['is_active'] != false).length,
        );

        if (!mounted) return;
        setState(() {
          _adminData = _AdminDashData(
            activeEmployees: activeEmpCount,
            totalWorkDays: attPresent > 0 ? attPresent : mealWorkDays,
            totalNightShifts: mealNightShifts,
            totalMealMoney: mealMoney,
            totalNightMoney: effectiveNightMoney,
            totalOtHours: attOt,
            totalAbsent: attAbsent > 0 ? attAbsent : Fmt.toInt(statsMap?['total_warnings']),
            totalForgotScan: attForgot,
            totalBaseSalary: totalBase,
            isLocked: attRes?['is_locked'] == true,
            deptCounts: deptMap,
            topEmployees: empItems.take(6).toList(),
          );
          _loading = false;
        });
      } else {
        final res = await api.get('/dashboard/my-stats', query: {'month_key': _monthKey});
        if (!mounted) return;
        setState(() {
          _workerData = res is Map ? Map<String, dynamic>.from(res) : {};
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

  void _openEmployeePreview(Map<String, dynamic> emp) {
    final active = emp['is_active'] != false;
    final hideAmounts = ref.read(appearanceProvider).hideAmounts;
    showXSheet<void>(
      context,
      title: emp['full_name']?.toString() ?? 'Nhân viên',
      subtitle: 'Mã NV #${emp['employee_code'] ?? '—'}',
      trailing: StatusChip(active ? 'Đang làm' : 'Đã nghỉ', tone: active ? Tone.success : Tone.danger, dense: true),
      builder: (_) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: InfoList([
          InfoRow('Bộ phận', emp['department']?.toString() ?? 'Chưa phân bộ phận'),
          InfoRow('Chức vụ', emp['position']?.toString() ?? '—'),
          InfoRow('Ca mặc định', emp['default_shift_code']?.toString() ?? '—'),
          InfoRow('Điện thoại', emp['phone']?.toString() ?? '—', copyable: true),
          InfoRow('Ngày vào làm', Fmt.dateVn(emp['join_date']?.toString())),
          InfoRow(
            'Lương cơ bản',
            hideAmounts ? '••••••••' : Fmt.vnd(emp['base_salary']),
            numeric: true,
            valueColor: context.c.primary,
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final hideAmounts = ref.watch(appearanceProvider.select((s) => s.hideAmounts));
    final c = context.c;
    final dark = context.isDark;
    final isManager = user?.isManager == true;
    final topPad = MediaQuery.paddingOf(context).top;
    final todayStr = DateFormat('EEE, dd/MM/yyyy', 'vi_VN').format(DateTime.now());

    return ValueListenableBuilder<double>(
      valueListenable: _pinnedOpacity,
      builder: (context, pinnedT, child) {
        final useDarkStatus = !dark && pinnedT > 0.55;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (useDarkStatus ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: Colors.transparent),
          child: child!,
        );
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _load,
              color: c.primary,
              backgroundColor: c.surface,
              edgeOffset: topPad + 12,
              child: CustomScrollView(
                controller: _scroll,
                physics: const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                slivers: [
                  // ── 1. Curved Brand Header Backdrop + Overlapping Floating Summary Card ──
                  SliverToBoxAdapter(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppHeaderBackdrop(
                          height: topPad + 178,
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 0),
                          child: XConstrainedBody(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Greeting Header Row
                                Row(children: [
                                  PressScale(
                                    onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.menu,
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(alpha: 0.20),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.55),
                                          width: 1.6,
                                        ),
                                      ),
                                      child: Text(
                                        user?.initials ?? 'HL',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_greeting()} · $todayStr',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.white.withValues(alpha: 0.84),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          user?.displayName ?? 'Hiệp Lợi HR',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 17.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _CircleHeaderBtn(
                                    icon: dark ? LucideIcons.sun : LucideIcons.moon,
                                    tooltip: dark ? 'Chế độ sáng' : 'Chế độ tối',
                                    onDark: true,
                                    onTap: () => ref
                                        .read(appearanceProvider.notifier)
                                        .toggleThemeQuick(Theme.of(context).brightness),
                                  ),
                                  const SizedBox(width: 8),
                                  _CircleHeaderBtn(
                                    icon: LucideIcons.refreshCw,
                                    tooltip: 'Làm mới dữ liệu',
                                    onDark: true,
                                    onTap: _load,
                                  ),
                                ]),
                                const SizedBox(height: 14),

                                // Floating Hero Summary Panel (exact XNK _TradeSummaryPanel aesthetic)
                                if (isManager)
                                  _AdminHeroPanel(
                                    monthKey: _monthKey,
                                    data: _adminData,
                                    loading: _loading,
                                    hideAmounts: hideAmounts,
                                    onMonthChanged: (mk) {
                                      setState(() => _monthKey = mk);
                                      _load();
                                    },
                                    onToggleHide: () => ref.read(appearanceProvider.notifier).toggleHideAmounts(),
                                    onTapAttendance: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
                                    onTapOvertime: () => pushPage(context, const OvertimeScreen()),
                                    onTapFinance: () => ref.read(shellTabProvider.notifier).state = ShellTab.finance,
                                  )
                                else
                                  _WorkerHeroPanel(
                                    monthKey: _monthKey,
                                    data: _workerData,
                                    loading: _loading,
                                    hideAmounts: hideAmounts,
                                    onMonthChanged: (mk) {
                                      setState(() => _monthKey = mk);
                                      _load();
                                    },
                                    onToggleHide: () => ref.read(appearanceProvider.notifier).toggleHideAmounts(),
                                    onTapAttendance: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── 2. Main Body Modules ──
                  SliverToBoxAdapter(
                    child: XConstrainedBody(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                        child: _loading
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 42),
                                child: Center(child: CircularProgressIndicator()),
                              )
                            : _error != null
                                ? XCard(child: XError(message: _error!, onRetry: _load))
                                : isManager
                                    ? _buildAdminBody(context, user!, hideAmounts)
                                    : _buildWorkerBody(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── 3. Smooth Scroll-Aware Frosted Top Bar (exact XNK pinned bar) ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<double>(
                valueListenable: _pinnedOpacity,
                builder: (ctx, t, _) {
                  if (t <= 0.01) return const SizedBox.shrink();
                  return IgnorePointer(
                    ignoring: t < 0.5,
                    child: Opacity(
                      opacity: t,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            padding: EdgeInsets.fromLTRB(16, topPad + 8, 12, 8),
                            decoration: BoxDecoration(
                              color: c.surface.withValues(alpha: dark ? 0.88 : 0.92),
                              border: Border(
                                bottom: BorderSide(color: c.border.withValues(alpha: 0.7), width: 0.7),
                              ),
                            ),
                            child: Row(children: [
                              const BrandBadge(size: 30),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(
                                    'Hiệp Lợi HR',
                                    style: ctx.tt.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    Fmt.monthLabel(_monthKey),
                                    style: ctx.tt.labelSmall?.copyWith(color: c.muted, fontSize: 11),
                                  ),
                                ]),
                              ),
                              _CircleHeaderBtn(
                                icon: dark ? LucideIcons.sun : LucideIcons.moon,
                                tooltip: dark ? 'Chế độ sáng' : 'Chế độ tối',
                                onDark: false,
                                onTap: () => ref
                                    .read(appearanceProvider.notifier)
                                    .toggleThemeQuick(Theme.of(context).brightness),
                              ),
                              const SizedBox(width: 8),
                              _CircleHeaderBtn(
                                icon: LucideIcons.refreshCw,
                                tooltip: 'Làm mới',
                                onDark: false,
                                onTap: _load,
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminBody(BuildContext context, AuthUser user, bool hideAmounts) {
    final c = context.c;
    final d = _adminData;
    final hasAlert = d.totalForgotScan > 0 || d.totalAbsent > 0;

    final sortedDepts = d.deptCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final totalDeptEmp = sortedDepts.fold<int>(0, (s, e) => s + e.value);

    final quickActions = <_QuickItem>[
      _QuickItem(
        icon: LucideIcons.users,
        label: 'Nhân sự',
        color: c.primary,
        bg: c.primarySoft,
        onTap: () => pushPage(context, const EmployeesScreen()),
      ),
      _QuickItem(
        icon: LucideIcons.trendingUp,
        label: 'Tăng ca OT',
        color: c.warn,
        bg: c.warnSoft,
        onTap: () => pushPage(context, const OvertimeScreen()),
      ),
      _QuickItem(
        icon: LucideIcons.utensils,
        label: 'Tiền ăn',
        color: c.success,
        bg: c.successSoft,
        onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.finance,
      ),
      _QuickItem(
        icon: LucideIcons.landmark,
        label: 'Công đoàn',
        color: const Color(0xFF0D9488),
        bg: context.isDark ? const Color(0xFF0D2D2B) : const Color(0xFFE6F7F5),
        onTap: () => pushPage(context, const UnionScreen()),
      ),
      if (user.isAdmin)
        _QuickItem(
          icon: LucideIcons.shieldAlert,
          label: 'Nhật ký',
          color: c.accent,
          bg: c.accentSoft,
          onTap: () => pushPage(context, const AuditScreen()),
        )
      else
        _QuickItem(
          icon: LucideIcons.clock,
          label: 'Chấm công',
          color: c.accent,
          bg: c.accentSoft,
          onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
        ),
      _QuickItem(
        icon: LucideIcons.palette,
        label: 'Giao diện',
        color: c.danger,
        bg: c.dangerSoft,
        onTap: () => pushPage(context, const AppearanceScreen()),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Anomaly Alert Card (mirrors XNK urgent ETA alert)
        if (hasAlert) ...[
          PressScale(
            onTap: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: d.totalForgotScan > 0 ? c.warnSoft : c.dangerSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: (d.totalForgotScan > 0 ? c.warn : c.danger).withValues(alpha: 0.26),
                  width: 0.9,
                ),
              ),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: (d.totalForgotScan > 0 ? c.warn : c.danger).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.triangleAlert,
                    size: 19,
                    color: d.totalForgotScan > 0 ? c.warn : c.danger,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      'Cần đối soát chấm công ${Fmt.monthLabel(_monthKey)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tt.titleSmall?.copyWith(
                        color: d.totalForgotScan > 0 ? c.warn : c.danger,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${d.totalForgotScan} lượt quên quẹt · ${d.totalAbsent} ngày vắng mặt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tt.bodySmall?.copyWith(color: c.textSub),
                    ),
                  ]),
                ),
                const SizedBox(width: 6),
                Icon(LucideIcons.chevronRight, size: 17, color: d.totalForgotScan > 0 ? c.warn : c.danger),
              ]),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Bento Quick Actions Grid (exact XNK 3-column rounded icon grid)
        XCard(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          child: _QuickActionGrid(items: quickActions),
        ),

        // Animated Department Distribution (mirrors XNK Voyage Pipeline)
        if (sortedDepts.isNotEmpty)
          XSection(
            title: 'Cơ cấu nhân sự theo bộ phận ($totalDeptEmp)',
            trailing: TextButton(
              onPressed: () => pushPage(context, const EmployeesScreen()),
              child: const Text('Danh bạ'),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                for (var i = 0; i < sortedDepts.take(6).length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Builder(builder: (_) {
                    final entry = sortedDepts[i];
                    final ratio = totalDeptEmp > 0 ? entry.value / totalDeptEmp : 0.0;
                    final barColor = i == 0
                        ? c.primary
                        : (i == 1 ? c.success : (i == 2 ? c.warn : c.accent));
                    return Row(children: [
                      SizedBox(
                        width: 96,
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tt.bodySmall?.copyWith(
                            color: c.textSub,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: ratio),
                          duration: Duration(milliseconds: 340 + i * 50),
                          curve: Curves.easeOutCubic,
                          builder: (_, val, _) => ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: val,
                              minHeight: 8,
                              backgroundColor: c.subtle,
                              valueColor: AlwaysStoppedAnimation(barColor),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${entry.value}',
                          textAlign: TextAlign.right,
                          style: AppTheme.num(size: 13.5, weight: FontWeight.w700, color: c.text),
                        ),
                      ),
                    ]);
                  }),
                ],
              ]),
            ),
          ),

        // Top Employees Card
        XSection(
          title: 'Nhân sự nổi bật',
          trailing: TextButton(
            onPressed: () => pushPage(context, const EmployeesScreen()),
            child: const Text('Xem tất cả'),
          ),
          child: d.topEmployees.isEmpty
              ? const XEmpty(icon: LucideIcons.users, title: 'Chưa có danh sách nhân sự')
              : InfoList([
                  for (final emp in d.topEmployees)
                    InkWell(
                      onTap: () => _openEmployeePreview(emp),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                        child: Row(children: [
                          XAvatar(name: emp['full_name']?.toString() ?? '?', radius: 19),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(
                                emp['full_name']?.toString() ?? '—',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tt.titleSmall?.copyWith(color: c.text),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Mã ${emp['employee_code'] ?? ''} · ${emp['department'] ?? 'Chưa phân bộ phận'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12),
                              ),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(
                              hideAmounts ? '••••••' : Fmt.compactVnd(emp['base_salary']),
                              style: AppTheme.num(size: 13.5, weight: FontWeight.w800, color: c.primary),
                            ),
                            if (emp['default_shift_code'] != null)
                              Text(
                                'Ca ${emp['default_shift_code']}',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.muted),
                              ),
                          ]),
                        ]),
                      ),
                    ),
                ]),
        ),
      ],
    );
  }

  Widget _buildWorkerBody(BuildContext context) {
    final c = context.c;
    final emp = _workerData?['employee'] is Map ? _workerData!['employee'] as Map : null;
    final att = _workerData?['attendance'] is Map ? _workerData!['attendance'] as Map : const {};
    final leave = _workerData?['leave'] is Map ? _workerData!['leave'] as Map : const {};
    final recent = ((_workerData?['recent_days'] as List?) ?? const []).whereType<Map>().toList();

    final leaveTotal = Fmt.toDouble(leave['total'], 12);
    final leaveUsed = Fmt.toDouble(leave['used']);
    final leaveRemain = Fmt.toDouble(leave['remaining']);
    final absent = Fmt.toInt(att['total_absent']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (emp != null) ...[
          XCard(
            child: Row(children: [
              XAvatar(name: emp['full_name']?.toString() ?? 'NV', radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(emp['full_name']?.toString() ?? '—', style: context.tt.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    'Mã ${emp['employee_code'] ?? '—'} · ${emp['department'] ?? 'Chưa phân bộ phận'}',
                    style: context.tt.bodySmall?.copyWith(color: c.muted),
                  ),
                ]),
              ),
              StatusChip(
                'Vắng: $absent',
                tone: absent > 0 ? Tone.danger : Tone.success,
                dense: true,
              ),
            ]),
          ),
          const SizedBox(height: 12),
        ],

        // Annual Leave Progress Card
        XCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('Quỹ phép năm', style: context.tt.titleSmall),
              ),
              StatusChip(
                'Còn ${Fmt.numStr(leaveRemain)} / ${Fmt.numStr(leaveTotal)} ngày',
                tone: leaveRemain > 0 ? Tone.success : Tone.warn,
                dense: true,
              ),
            ]),
            const SizedBox(height: 12),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: leaveTotal > 0 ? (leaveUsed / leaveTotal).clamp(0.0, 1.0) : 0.0),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 9,
                  backgroundColor: c.subtle,
                  valueColor: AlwaysStoppedAnimation(c.primary),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Đã sử dụng ${Fmt.numStr(leaveUsed)} ngày phép trong năm',
              style: context.tt.bodySmall?.copyWith(color: c.muted),
            ),
          ]),
        ),

        XSection(
          title: 'Chấm công gần đây',
          trailing: TextButton(
            onPressed: () => ref.read(shellTabProvider.notifier).state = ShellTab.attendance,
            child: const Text('Tất cả'),
          ),
          child: recent.isEmpty
              ? const XEmpty(icon: LucideIcons.clock, title: 'Chưa có dữ liệu chấm công tháng này')
              : InfoList([
                  for (final r in recent)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                      child: Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(11)),
                          child: Icon(LucideIcons.calendarCheck, size: 18, color: c.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(Fmt.dateVn(r['date']?.toString()), style: context.tt.titleSmall),
                            const SizedBox(height: 2),
                            Text(
                              'Vào: ${r['check_in'] ?? '—'}  ·  Ra: ${r['check_out'] ?? '—'}',
                              style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12),
                            ),
                          ]),
                        ),
                        Text(
                          '${Fmt.numStr(r['hours'])}h',
                          style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.success),
                        ),
                      ]),
                    ),
                ]),
        ),
      ],
    );
  }
}

class _AdminHeroPanel extends StatelessWidget {
  final String monthKey;
  final _AdminDashData data;
  final bool loading;
  final bool hideAmounts;
  final ValueChanged<String> onMonthChanged;
  final VoidCallback onToggleHide;
  final VoidCallback onTapAttendance;
  final VoidCallback onTapOvertime;
  final VoidCallback onTapFinance;

  const _AdminHeroPanel({
    required this.monthKey,
    required this.data,
    required this.loading,
    required this.hideAmounts,
    required this.onMonthChanged,
    required this.onToggleHide,
    required this.onTapAttendance,
    required this.onTapOvertime,
    required this.onTapFinance,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = context.isDark;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.border.withValues(alpha: 0.75), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: c.primaryDark.withValues(alpha: dark ? 0.30 : 0.13),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              HLMonthBar(monthKey: monthKey, isLocked: data.isLocked, onChanged: onMonthChanged),
              const Spacer(),
              PressScale(
                onTap: onToggleHide,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(10)),
                  child: Icon(
                    hideAmounts ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 16,
                    color: c.textSub,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Text(
              'Tổng tiền ăn & phụ cấp ca đêm',
              style: context.tt.bodySmall?.copyWith(color: c.muted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Align(
                    key: ValueKey('$hideAmounts|${data.totalAllowance}|$loading'),
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        loading
                            ? '—'
                            : (hideAmounts ? '•••••••• đ' : Fmt.vnd(data.totalAllowance)),
                        style: AppTheme.num(
                          size: 25,
                          weight: FontWeight.w800,
                          color: c.text,
                          letterSpacing: hideAmounts ? 2.2 : -0.6,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                '${data.activeEmployees} nhân sự',
                tone: data.isLocked ? Tone.warn : Tone.primary,
                icon: LucideIcons.users,
                dense: true,
              ),
            ]),
          ]),
        ),

        // Twin Soft Recessed Sub-Metric Cards (exact XNK _SubMetric style)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            Expanded(
              child: _SubMetric(
                icon: LucideIcons.calendarCheck,
                color: c.success,
                bg: c.successSoft,
                label: 'Ngày đi làm',
                value: '${data.totalWorkDays} ngày',
                sub: '${data.totalNightShifts} ca đêm',
                onTap: onTapAttendance,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SubMetric(
                icon: LucideIcons.trendingUp,
                color: c.warn,
                bg: c.warnSoft,
                label: 'Tổng tăng ca OT',
                value: '${Fmt.numStr(data.totalOtHours)}h',
                sub: data.totalForgotScan > 0 ? '${data.totalForgotScan} quên quẹt' : 'Đủ dữ liệu quẹt',
                onTap: onTapOvertime,
              ),
            ),
          ]),
        ),

        // Compact Footer Link Strip
        InkWell(
          onTap: onTapFinance,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(21)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: c.subtle.withValues(alpha: dark ? 0.65 : 0.78),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(21)),
            ),
            child: Row(children: [
              Icon(LucideIcons.wallet, size: 14, color: c.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  hideAmounts
                      ? 'Quỹ lương CB: •••••• · Xem lương, tiền ăn & phép'
                      : 'Quỹ lương CB: ${Fmt.compactVnd(data.totalBaseSalary)} · Tiền ăn: ${Fmt.compactVnd(data.totalMealMoney)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.bodySmall?.copyWith(color: c.textSub, fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 15, color: c.muted),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _WorkerHeroPanel extends StatelessWidget {
  final String monthKey;
  final Map<String, dynamic>? data;
  final bool loading;
  final bool hideAmounts;
  final ValueChanged<String> onMonthChanged;
  final VoidCallback onToggleHide;
  final VoidCallback onTapAttendance;

  const _WorkerHeroPanel({
    required this.monthKey,
    required this.data,
    required this.loading,
    required this.hideAmounts,
    required this.onMonthChanged,
    required this.onToggleHide,
    required this.onTapAttendance,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final att = data?['attendance'] is Map ? data!['attendance'] as Map : const {};
    final present = Fmt.toInt(att['total_present']);
    final hours = Fmt.toDouble(att['total_hours']);
    final ot = Fmt.toDouble(att['total_ot']);
    final meal = Fmt.toDouble(att['total_meal_allowance']);

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.border.withValues(alpha: 0.75), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: c.primaryDark.withValues(alpha: context.isDark ? 0.30 : 0.13),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              HLMonthBar(monthKey: monthKey, onChanged: onMonthChanged),
              const Spacer(),
              PressScale(
                onTap: onToggleHide,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(10)),
                  child: Icon(hideAmounts ? LucideIcons.eyeOff : LucideIcons.eye, size: 16, color: c.textSub),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Text('Phụ cấp tiền ăn tháng này', style: context.tt.bodySmall?.copyWith(color: c.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: Text(
                  loading ? '—' : (hideAmounts ? '•••••••• đ' : Fmt.vnd(meal)),
                  style: AppTheme.num(size: 25, weight: FontWeight.w800, color: c.text),
                ),
              ),
              StatusChip('$present / 26 công', tone: Tone.success, dense: true),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            Expanded(
              child: _SubMetric(
                icon: LucideIcons.clock,
                color: c.primary,
                bg: c.primarySoft,
                label: 'Giờ làm thực tế',
                value: '${Fmt.numStr(hours)}h',
                sub: '$present ngày công',
                onTap: onTapAttendance,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SubMetric(
                icon: LucideIcons.trendingUp,
                color: c.warn,
                bg: c.warnSoft,
                label: 'Giờ tăng ca OT',
                value: '${Fmt.numStr(ot)}h',
                sub: 'Tổng OT tháng',
                onTap: onTapAttendance,
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _SubMetric extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bg;
  final String label;
  final String value;
  final String sub;
  final VoidCallback onTap;

  const _SubMetric({
    required this.icon,
    required this.color,
    required this.bg,
    required this.label,
    required this.value,
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.subtle.withValues(alpha: context.isDark ? 0.72 : 0.78),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
              child: Icon(icon, size: 13, color: color),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.bodySmall?.copyWith(color: c.textSub, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppTheme.num(size: 16.5, weight: FontWeight.w800, color: c.text)),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: c.muted, fontWeight: FontWeight.w500),
          ),
        ]),
      ),
    );
  }
}

class _QuickItem {
  final IconData icon;
  final String label;
  final Color color;
  final Color bg;
  final VoidCallback onTap;

  const _QuickItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.bg,
    required this.onTap,
  });
}

class _QuickActionGrid extends StatelessWidget {
  final List<_QuickItem> items;
  const _QuickActionGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(builder: (_, box) {
      final cols = box.maxWidth >= 520 ? 6 : 3;
      final rows = <Widget>[];
      for (var i = 0; i < items.length; i += cols) {
        if (i > 0) rows.add(const SizedBox(height: 14));
        rows.add(Row(children: [
          for (var j = 0; j < cols; j++)
            Expanded(
              child: i + j < items.length
                  ? PressScale(
                      onTap: items[i + j].onTap,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: items[i + j].bg,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(items[i + j].icon, size: 21, color: items[i + j].color),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          items[i + j].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textSub),
                        ),
                      ]),
                    )
                  : const SizedBox.shrink(),
            ),
        ]));
      }
      return Column(children: rows);
    });
  }
}

class _CircleHeaderBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool onDark;
  final VoidCallback onTap;

  const _CircleHeaderBtn({
    required this.icon,
    required this.tooltip,
    required this.onDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tooltip(
      message: tooltip,
      child: PressScale(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onDark ? Colors.white.withValues(alpha: 0.18) : c.surface,
            shape: BoxShape.circle,
            border: onDark ? null : Border.all(color: c.border.withValues(alpha: 0.85), width: 0.8),
            boxShadow: onDark ? null : [BoxShadow(color: c.cardShadow, blurRadius: 8, offset: const Offset(0, 2))],
          ),
          child: Icon(icon, size: 17.5, color: onDark ? Colors.white : c.text),
        ),
      ),
    );
  }
}
