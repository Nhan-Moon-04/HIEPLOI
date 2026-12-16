import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

String _moneyText(dynamic value, bool hide, {bool compact = false, bool suffix = true}) {
  if (hide) return '••••••';
  return compact ? Fmt.compactVnd(value) : Fmt.vnd(value, suffix: suffix);
}

class FinanceLeaveScreen extends ConsumerStatefulWidget {
  const FinanceLeaveScreen({super.key});

  @override
  ConsumerState<FinanceLeaveScreen> createState() => _FinanceLeaveScreenState();
}

class _FinanceLeaveScreenState extends ConsumerState<FinanceLeaveScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hideAmounts = ref.watch(appearanceProvider.select((s) => s.hideAmounts));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thu nhập & Phép'),
        actions: [
          IconButton(
            onPressed: () => ref.read(appearanceProvider.notifier).toggleHideAmounts(),
            icon: Icon(hideAmounts ? LucideIcons.eyeOff : LucideIcons.eye, size: 19),
            tooltip: hideAmounts ? 'Hiện số tiền' : 'Ẩn số tiền',
          ),
          const SizedBox(width: 4),
        ],
        bottom: XPillTabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: 'Tiền ăn'),
            Tab(text: 'Lương CB'),
            Tab(text: 'Tạm ứng'),
            Tab(text: 'Phép năm'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: const [
          _MealAllowanceTab(),
          _BaseSalaryTab(),
          _LoansTab(),
          _LeaveSummaryTab(),
        ],
      ),
    );
  }
}

// ═════════════════════════ TAB 1: Tiền ăn & Phụ cấp đêm ═════════════════════════

class _MealAllowanceTab extends ConsumerStatefulWidget {
  const _MealAllowanceTab();

  @override
  ConsumerState<_MealAllowanceTab> createState() => _MealAllowanceTabState();
}

class _MealAllowanceTabState extends ConsumerState<_MealAllowanceTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _period = 'full'; // full | h1 | h2
  String _search = '';
  bool _loading = true;
  String? _error;
  String _rangeLabel = '';
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _rows = [];

  @override
  bool get wantKeepAlive => true;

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

  (String, String) _computeRange() {
    final parts = _monthKey.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? DateTime.now().month;
    final lastDay = DateTime(y, m + 1, 0).day;
    final endFull = '$_monthKey-${lastDay.toString().padLeft(2, '0')}';
    return switch (_period) {
      'h1' => ('$_monthKey-01', '$_monthKey-15'),
      'h2' => ('$_monthKey-16', endFull),
      _ => ('$_monthKey-01', endFull),
    };
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final (startDate, endDate) = _computeRange();
    try {
      final res = await ref.read(apiClientProvider).get(
        '/meal-allowance',
        query: {'start_date': startDate, 'end_date': endDate},
      );
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _rangeLabel = '${Fmt.dateVn(startDate)} – ${Fmt.dateVn(endDate)}';
        _summary = Map<String, dynamic>.from(map['summary'] as Map? ?? const {});
        _rows = (map['rows'] as List? ?? const [])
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

  void _openMealSheet(Map<String, dynamic> row, bool hide) {
    final name = row['full_name']?.toString() ?? 'Nhân viên';
    final code = row['employee_code']?.toString() ?? '';
    final dept = row['department']?.toString() ?? 'Chưa phân bộ phận';
    final workDays = Fmt.toDouble(row['work_days']);
    final dayShifts = Fmt.toDouble(row['day_shifts']);
    final nightShifts = Fmt.toDouble(row['night_shifts']);
    final leaveDays = Fmt.toDouble(row['leave_days']);
    final mealCount = Fmt.toDouble(row['meal_count']);
    final mealRate = Fmt.toDouble(row['meal_rate']);
    final totalMeal = Fmt.toDouble(row['total_meal']);

    showXSheet(
      context,
      title: name,
      subtitle: 'Mã $code · $dept',
      trailing: StatusChip('${Fmt.numStr(workDays)} công', tone: Tone.success, dense: true),
      builder: (ctx) {
        final c = ctx.c;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              XCard(
                color: c.primarySoft,
                accent: c.primary,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tổng tiền ăn kỳ này', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.primary)),
                          const SizedBox(height: 4),
                          Text(
                            _moneyText(totalMeal, hide),
                            style: AppTheme.num(size: 22, weight: FontWeight.w800, color: c.primary),
                          ),
                        ],
                      ),
                    ),
                    StatusChip('${Fmt.numStr(mealCount)} suất', tone: Tone.primary),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              XCard(
                padding: EdgeInsets.zero,
                child: InfoList([
                  InfoRow('Kỳ chấm công', _rangeLabel),
                  InfoRow('Ngày đi làm', '${Fmt.numStr(workDays)} ngày', numeric: true, valueColor: c.success),
                  InfoRow('Ca ngày', '${Fmt.numStr(dayShifts)} ca', numeric: true),
                  InfoRow('Ca đêm', '${Fmt.numStr(nightShifts)} ca', numeric: true, valueColor: nightShifts > 0 ? c.accent : null),
                  InfoRow('Nghỉ phép', '${Fmt.numStr(leaveDays)} ngày', numeric: true),
                  InfoRow('Số suất cơm', '${Fmt.numStr(mealCount)} suất', numeric: true),
                  InfoRow('Đơn giá suất ăn', _moneyText(mealRate, hide), numeric: true),
                  InfoRow('Thành tiền ăn', _moneyText(totalMeal, hide), numeric: true, valueColor: c.primary),
                ]),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final hide = ref.watch(appearanceProvider.select((s) => s.hideAmounts));
    final isManager = ref.watch(authProvider).user?.isManager == true;

    final q = Fmt.normalize(_search);
    final filtered = _rows.where((r) {
      if (q.isEmpty) return true;
      final hay = Fmt.normalize('${r['full_name'] ?? ''} ${r['employee_code'] ?? ''} ${r['department'] ?? ''}');
      return hay.contains(q);
    }).toList();

    final sumMeal = _summary.containsKey('total_meal')
        ? Fmt.toDouble(_summary['total_meal'])
        : filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['total_meal']));
    final sumNightAllow = Fmt.toDouble(_summary['night_allowance']);
    final sumWorkDays = _summary.containsKey('total_work_days')
        ? Fmt.toDouble(_summary['total_work_days'])
        : filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['work_days']));
    final sumNightShifts = _summary.containsKey('total_night_shifts')
        ? Fmt.toDouble(_summary['total_night_shifts'])
        : filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['night_shifts']));

    return XConstrainedBody(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 124),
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
                if (_rangeLabel.isNotEmpty)
                  Flexible(
                    child: Text(
                      _rangeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.num(size: 11.5, weight: FontWeight.w600, color: c.muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            XSegmented<String>(
              options: const [
                ('full', 'Cả tháng'),
                ('h1', 'Đợt 1 (1–15)'),
                ('h2', 'Đợt 2 (16–cuối)'),
              ],
              selected: _period,
              onChanged: (p) {
                setState(() => _period = p);
                _load();
              },
            ),
            if (isManager) ...[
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
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              XError(message: _error!, onRetry: _load)
            else if (_rows.isEmpty)
              const XEmpty(icon: LucideIcons.utensils, title: 'Chưa có dữ liệu tiền ăn kỳ này')
            else ...[
              MetricGrid([
                MetricTile(
                  label: 'Tổng tiền ăn',
                  value: _moneyText(sumMeal, hide, compact: true),
                  sub: '${Fmt.toInt(_summary['total_employees'], _rows.length)} nhân sự',
                  icon: LucideIcons.utensils,
                  tone: Tone.primary,
                ),
                MetricTile(
                  label: 'Phụ cấp đêm',
                  value: _moneyText(sumNightAllow, hide, compact: true),
                  sub: '${Fmt.numStr(sumNightShifts)} ca đêm',
                  icon: LucideIcons.moon,
                  tone: Tone.accent,
                ),
                MetricTile(
                  label: 'Ngày đi làm',
                  value: Fmt.numStr(sumWorkDays),
                  sub: 'Tổng công kỳ chọn',
                  icon: LucideIcons.calendarCheck,
                  tone: Tone.success,
                ),
                MetricTile(
                  label: 'Tổng suất cơm',
                  value: Fmt.numStr(_summary['total_meal_count'] ?? filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['meal_count']))),
                  sub: 'Bữa ăn ghi nhận',
                  icon: LucideIcons.soup,
                  tone: Tone.warn,
                ),
              ]),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const XEmpty(icon: LucideIcons.searchX, title: 'Không tìm thấy nhân sự')
              else
                for (final r in filtered) ...[
                  Builder(builder: (_) {
                    final name = r['full_name']?.toString() ?? '—';
                    final code = r['employee_code']?.toString() ?? '';
                    final dept = r['department']?.toString() ?? 'Chưa phân bộ phận';
                    final workDays = Fmt.toDouble(r['work_days']);
                    final meals = Fmt.toDouble(r['meal_count']);
                    final nights = Fmt.toDouble(r['night_shifts']);
                    return XCard(
                      onTap: () => _openMealSheet(r, hide),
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
                                const SizedBox(height: 3),
                                Text(
                                  'Mã $code · $dept',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: c.muted),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusChip('${Fmt.numStr(workDays)} công', tone: Tone.success, dense: true),
                                    StatusChip('${Fmt.numStr(meals)} suất', tone: Tone.neutral, dense: true),
                                    if (nights > 0) StatusChip('${Fmt.numStr(nights)} đêm', tone: Tone.accent, dense: true),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _moneyText(r['total_meal'], hide),
                                style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                              ),
                              const SizedBox(height: 4),
                              Icon(LucideIcons.chevronRight, size: 15, color: c.muted),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 9),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════ TAB 2: Lương cơ bản & Lịch sử ═════════════════════════

class _BaseSalaryTab extends ConsumerStatefulWidget {
  const _BaseSalaryTab();

  @override
  ConsumerState<_BaseSalaryTab> createState() => _BaseSalaryTabState();
}

class _BaseSalaryTabState extends ConsumerState<_BaseSalaryTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _search = '';
  bool _loading = true;
  String? _error;
  bool _isLocked = false;
  double _standardDays = 26;
  List<Map<String, dynamic>> _rows = [];

  @override
  bool get wantKeepAlive => true;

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
        '/salaries/base',
        query: {'month_key': _monthKey},
      );
      final map = Map<String, dynamic>.from(res as Map);
      final list = (map['rows'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _isLocked = map['is_locked'] == true;
        _standardDays = Fmt.toDouble(map['standard_days'], 26);
        _rows = list;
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

  void _openHistory(Map<String, dynamic> row, bool hide) {
    final empId = row['employee_id'];
    final name = row['full_name']?.toString() ?? 'Nhân viên';
    final code = row['employee_code']?.toString() ?? '';
    final dept = row['department']?.toString() ?? '—';
    final api = ref.read(apiClientProvider);

    showXSheet(
      context,
      title: 'Lịch sử lương — $name',
      subtitle: 'Mã $code · $dept',
      expand: true,
      builder: (ctx) => FutureBuilder<dynamic>(
        future: api.get('/salaries/history', query: {'employee_id': empId}),
        builder: (ctx, snap) {
          final c = ctx.c;
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return XEmpty(
              icon: LucideIcons.circleAlert,
              title: 'Không tải được lịch sử',
              subtitle: snap.error.toString(),
            );
          }
          final items = (snap.data as List? ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (items.isEmpty) {
            return const XEmpty(icon: LucideIcons.history, title: 'Chưa có lịch sử lương');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) {
              final h = items[i];
              return XCard(
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(12)),
                      child: Icon(LucideIcons.calendar, size: 18, color: c.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Fmt.monthLabel(h['month_key']?.toString() ?? ''),
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Phụ cấp: ${_moneyText(h['allowance'], hide)} · HS: ${Fmt.numStr(h['salary_coefficient'])}',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _moneyText(h['base_salary'], hide),
                      style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final hide = ref.watch(appearanceProvider.select((s) => s.hideAmounts));
    final isManager = ref.watch(authProvider).user?.isManager == true;

    final q = Fmt.normalize(_search);
    final filtered = _rows.where((r) {
      if (q.isEmpty) return true;
      final hay = Fmt.normalize('${r['full_name'] ?? ''} ${r['employee_code'] ?? ''} ${r['department'] ?? ''}');
      return hay.contains(q);
    }).toList();

    final totalBase = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['base_salary']));
    final totalAllow = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['allowance']));

    return XConstrainedBody(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 124),
          children: [
            Row(
              children: [
                HLMonthBar(
                  monthKey: _monthKey,
                  isLocked: _isLocked,
                  onChanged: (m) {
                    setState(() => _monthKey = m);
                    _load();
                  },
                ),
                const Spacer(),
                StatusChip(
                  'Công chuẩn: ${Fmt.numStr(_standardDays)}',
                  tone: _isLocked ? Tone.warn : Tone.primary,
                  dense: true,
                ),
              ],
            ),
            if (isManager) ...[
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
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              XError(message: _error!, onRetry: _load)
            else if (filtered.isEmpty)
              const XEmpty(icon: LucideIcons.wallet, title: 'Chưa có dữ liệu lương tháng này')
            else ...[
              MetricGrid([
                MetricTile(
                  label: 'Tổng lương CB',
                  value: _moneyText(totalBase, hide, compact: true),
                  sub: '${filtered.length} nhân sự',
                  icon: LucideIcons.banknote,
                  tone: Tone.primary,
                ),
                MetricTile(
                  label: 'Tổng phụ cấp',
                  value: _moneyText(totalAllow, hide, compact: true),
                  sub: _isLocked ? 'Đã khóa sổ' : 'Đang mở kỳ',
                  icon: LucideIcons.wallet,
                  tone: Tone.success,
                ),
              ]),
              const SizedBox(height: 12),
              for (final r in filtered) ...[
                XCard(
                  onTap: () => _openHistory(r, hide),
                  child: Row(
                    children: [
                      XAvatar(name: r['full_name']?.toString() ?? 'HL', radius: 19),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r['full_name']?.toString() ?? '—',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Mã ${r['employee_code'] ?? ''} · ${r['department'] ?? 'Chưa phân bộ phận'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _moneyText(r['base_salary'], hide),
                            style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'PC: ${_moneyText(r['allowance'], hide)}',
                            style: TextStyle(fontSize: 11.5, color: c.success, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════ TAB 3: Tạm ứng / Khoản vay ═════════════════════════

class _LoansTab extends ConsumerStatefulWidget {
  const _LoansTab();

  @override
  ConsumerState<_LoansTab> createState() => _LoansTabState();
}

class _LoansTabState extends ConsumerState<_LoansTab>
    with AutomaticKeepAliveClientMixin {
  String _filter = 'all'; // all | active | paid
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _loans = [];

  @override
  bool get wantKeepAlive => true;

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
      final res = await ref.read(apiClientProvider).get('/salaries/loans');
      final list = (res as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _loans = list;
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

  bool _isDone(Map<String, dynamic> l) {
    final status = (l['status']?.toString() ?? '').toLowerCase();
    return status == 'paid' || Fmt.toDouble(l['remaining']) <= 0;
  }

  void _openInstallments(Map<String, dynamic> loan, bool hide) {
    final api = ref.read(apiClientProvider);
    final id = loan['id'];
    showXSheet(
      context,
      title: 'Lịch khấu trừ — ${loan['full_name'] ?? ''}',
      subtitle: 'Tổng ứng: ${_moneyText(loan['total_amount'], hide)} · Còn: ${_moneyText(loan['remaining'], hide)}',
      expand: true,
      builder: (ctx) => FutureBuilder<dynamic>(
        future: api.get('/salaries/loans/$id/installments'),
        builder: (ctx, snap) {
          final c = ctx.c;
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return XEmpty(
              icon: LucideIcons.circleAlert,
              title: 'Không tải được kỳ trả',
              subtitle: snap.error.toString(),
            );
          }
          final rows = (snap.data as List? ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (rows.isEmpty) {
            return const XEmpty(icon: LucideIcons.calendar, title: 'Chưa có lịch trả góp');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) {
              final it = rows[i];
              final paid = it['paid'] == true;
              return XCard(
                accent: paid ? c.success : c.warn,
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: paid ? c.successSoft : c.warnSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '#${it['installment_no'] ?? (i + 1)}',
                        style: AppTheme.num(size: 12.5, weight: FontWeight.w800, color: paid ? c.success : c.warn),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Fmt.monthLabel(it['month_key']?.toString() ?? ''),
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                          ),
                          if ((it['notes']?.toString() ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(it['notes'].toString(), style: TextStyle(fontSize: 12, color: c.muted)),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(_moneyText(it['amount'], hide), style: AppTheme.num(size: 13.5, weight: FontWeight.w800, color: c.text)),
                        const SizedBox(height: 4),
                        StatusChip(paid ? 'Đã trừ' : 'Chưa trừ', tone: paid ? Tone.success : Tone.warn, dense: true),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final hide = ref.watch(appearanceProvider.select((s) => s.hideAmounts));

    final activeList = _loans.where((l) => !_isDone(l)).toList();
    final paidList = _loans.where(_isDone).toList();
    final filtered = switch (_filter) {
      'active' => activeList,
      'paid' => paidList,
      _ => _loans,
    };

    final totalRemaining = _loans.fold<double>(0, (s, l) => s + Fmt.toDouble(l['remaining']));

    return XConstrainedBody(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 124),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              XError(message: _error!, onRetry: _load)
            else if (_loans.isEmpty)
              const XEmpty(icon: LucideIcons.banknote, title: 'Không có khoản tạm ứng nào')
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: MetricGrid([
                  MetricTile(
                    label: 'Dư nợ còn lại',
                    value: _moneyText(totalRemaining, hide, compact: true),
                    sub: '${_loans.length} phiếu tạm ứng',
                    icon: LucideIcons.wallet,
                    tone: totalRemaining > 0 ? Tone.warn : Tone.success,
                  ),
                  MetricTile(
                    label: 'Đang khấu trừ',
                    value: '${activeList.length}',
                    sub: '${paidList.length} đã tất toán',
                    icon: LucideIcons.clock,
                    tone: Tone.primary,
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              XFilterChips<String>(
                options: const [
                  ('all', 'Tất cả'),
                  ('active', 'Đang trừ'),
                  ('paid', 'Đã tất toán'),
                ],
                selected: _filter,
                counts: {
                  'all': _loans.length,
                  'active': activeList.length,
                  'paid': paidList.length,
                },
                onChanged: (v) => setState(() => _filter = v),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const XEmpty(icon: LucideIcons.banknote, title: 'Không có phiếu ở mục này')
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (final l in filtered) ...[
                        Builder(builder: (_) {
                          final done = _isDone(l);
                          final total = Fmt.toDouble(l['total_amount']);
                          final paid = Fmt.toDouble(l['paid_amount']);
                          final remaining = Fmt.toDouble(l['remaining']);
                          final pct = total > 0 ? (paid / total).clamp(0.0, 1.0) : (done ? 1.0 : 0.0);
                          final name = l['full_name']?.toString() ?? '—';
                          return XCard(
                            onTap: () => _openInstallments(l, hide),
                            accent: done ? c.success : c.warn,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    XAvatar(name: name, radius: 18),
                                    const SizedBox(width: 11),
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
                                          Text(
                                            'Mã ${l['employee_code'] ?? ''} · Ngày ứng ${Fmt.dateVn(l['loan_date']?.toString())}',
                                            style: TextStyle(fontSize: 11.5, color: c.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    StatusChip(done ? 'Tất toán' : 'Đang trừ', tone: done ? Tone.success : Tone.warn, dense: true),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(Sp.rPill),
                                  child: LinearProgressIndicator(
                                    value: pct,
                                    minHeight: 6,
                                    backgroundColor: c.subtle,
                                    valueColor: AlwaysStoppedAnimation(done ? c.success : c.primary),
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Đã trả: ${_moneyText(paid, hide)} / ${_moneyText(total, hide)}',
                                        style: TextStyle(fontSize: 12, color: c.textSub, fontWeight: FontWeight.w500)),
                                    Text(
                                      'Còn: ${_moneyText(remaining, hide)}',
                                      style: AppTheme.num(
                                        size: 13,
                                        weight: FontWeight.w800,
                                        color: done ? c.success : c.danger,
                                      ),
                                    ),
                                  ],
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
    );
  }
}

// ═════════════════════════ TAB 4: Tổng hợp phép năm ═════════════════════════

class _LeaveSummaryTab extends ConsumerStatefulWidget {
  const _LeaveSummaryTab();

  @override
  ConsumerState<_LeaveSummaryTab> createState() => _LeaveSummaryTabState();
}

class _LeaveSummaryTabState extends ConsumerState<_LeaveSummaryTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  int _year = DateTime.now().year;
  String _search = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  bool get wantKeepAlive => true;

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
      final res = await ref.read(apiClientProvider).get('/leave/summary', query: {'year': _year});
      final list = (res as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _rows = list;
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

  void _openDetails(Map<String, dynamic> row) {
    final api = ref.read(apiClientProvider);
    final empId = row['id'];
    showXSheet(
      context,
      title: 'Ngày nghỉ $_year — ${row['full_name'] ?? ''}',
      subtitle: 'Phép năm: ${Fmt.numStr(row['used'])}/${Fmt.numStr(row['entitlement'])} · Còn: ${Fmt.numStr(row['remaining'])} ngày',
      expand: true,
      builder: (ctx) => FutureBuilder<dynamic>(
        future: api.get('/leave/details/$empId', query: {'year': _year}),
        builder: (ctx, snap) {
          final c = ctx.c;
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return XEmpty(
              icon: LucideIcons.circleAlert,
              title: 'Không tải được chi tiết',
              subtitle: snap.error.toString(),
            );
          }
          final items = (snap.data as List? ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (items.isEmpty) {
            return const XEmpty(icon: LucideIcons.calendar, title: 'Chưa có ngày nghỉ phép trong năm');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final d = items[i];
              return XCard(
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(11)),
                      child: Icon(LucideIcons.calendarDays, size: 18, color: c.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Fmt.dateVn(d['work_date']?.toString()), style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                          if ((d['notes']?.toString() ?? '').isNotEmpty)
                            Text(d['notes'].toString(), style: TextStyle(fontSize: 12, color: c.muted)),
                        ],
                      ),
                    ),
                    StatusChip(d['shift_code']?.toString() ?? 'P', tone: Tone.primary, dense: true),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final isManager = ref.watch(authProvider).user?.isManager == true;

    final q = Fmt.normalize(_search);
    final filtered = _rows.where((r) {
      if (q.isEmpty) return true;
      final hay = Fmt.normalize('${r['full_name'] ?? ''} ${r['employee_code'] ?? ''} ${r['department'] ?? ''}');
      return hay.contains(q);
    }).toList();

    final sumEntitlement = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['entitlement']));
    final sumUsed = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['used']));
    final sumRemaining = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['remaining']));
    final sumAbsent = filtered.fold<double>(0, (s, r) => s + Fmt.toDouble(r['absent_days']));

    return XConstrainedBody(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 124),
          children: [
            Row(
              children: [
                HLYearBar(
                  year: _year,
                  onChanged: (y) {
                    setState(() => _year = y);
                    _load();
                  },
                ),
                const Spacer(),
                StatusChip('${filtered.length} nhân sự', tone: Tone.neutral, dense: true),
              ],
            ),
            if (isManager) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Tìm mã NV, họ tên…',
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
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              XError(message: _error!, onRetry: _load)
            else if (filtered.isEmpty)
              const XEmpty(icon: LucideIcons.calendar, title: 'Chưa có dữ liệu phép năm')
            else ...[
              MetricGrid([
                MetricTile(
                  label: 'Tổng phép năm',
                  value: Fmt.numStr(sumEntitlement),
                  sub: 'Định mức $_year',
                  icon: LucideIcons.calendar,
                  tone: Tone.primary,
                ),
                MetricTile(
                  label: 'Đã sử dụng',
                  value: Fmt.numStr(sumUsed),
                  sub: 'Ngày nghỉ phép',
                  icon: LucideIcons.calendarCheck,
                  tone: Tone.accent,
                ),
                MetricTile(
                  label: 'Còn lại',
                  value: Fmt.numStr(sumRemaining),
                  sub: 'Phép chưa nghỉ',
                  icon: LucideIcons.sparkles,
                  tone: Tone.success,
                ),
                MetricTile(
                  label: 'Vắng không phép',
                  value: Fmt.numStr(sumAbsent),
                  sub: 'Ghi nhận trong năm',
                  icon: LucideIcons.userX,
                  tone: sumAbsent > 0 ? Tone.danger : Tone.neutral,
                ),
              ]),
              const SizedBox(height: 12),
              for (final r in filtered) ...[
                Builder(builder: (_) {
                  final name = r['full_name']?.toString() ?? '—';
                  final used = Fmt.toDouble(r['used']);
                  final ent = Fmt.toDouble(r['entitlement']);
                  final rem = Fmt.toDouble(r['remaining']);
                  final abs = Fmt.toDouble(r['absent_days']);
                  final ratio = ent > 0 ? (used / ent).clamp(0.0, 1.0) : 0.0;
                  return XCard(
                    onTap: () => _openDetails(r),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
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
                                    'Mã ${r['employee_code'] ?? ''} · Dùng ${Fmt.numStr(used)}/${Fmt.numStr(ent)}${abs > 0 ? ' · Vắng KP: ${Fmt.numStr(abs)}' : ''}',
                                    style: TextStyle(fontSize: 12, color: c.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusChip(
                              'Còn ${Fmt.numStr(rem)}d',
                              tone: rem > 0 ? Tone.success : Tone.warn,
                              dense: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(Sp.rPill),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 5,
                            backgroundColor: c.subtle,
                            valueColor: AlwaysStoppedAnimation(rem > 0 ? c.primary : c.warn),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 9),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
