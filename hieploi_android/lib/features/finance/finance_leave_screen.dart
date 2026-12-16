import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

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
    final c = context.c;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lương, Tiền ăn & Phép'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border, width: 0.9),
            ),
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: false,
              dividerColor: Colors.transparent,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.all(3),
              indicator: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(9),
                boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 4, offset: const Offset(0, 1))],
              ),
              labelColor: c.primary,
              unselectedLabelColor: c.muted,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              tabs: const [
                Tab(text: 'Lương CB'),
                Tab(text: 'Tạm ứng'),
                Tab(text: 'Tiền ăn'),
                Tab(text: 'Phép năm'),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: const [
          _BaseSalaryTab(),
          _LoansTab(),
          _MealAllowanceTab(),
          _LeaveSummaryTab(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1: Lương cơ bản & Lịch sử lương
// ─────────────────────────────────────────────────────────────────────────────
class _BaseSalaryTab extends ConsumerStatefulWidget {
  const _BaseSalaryTab();

  @override
  ConsumerState<_BaseSalaryTab> createState() => _BaseSalaryTabState();
}

class _BaseSalaryTabState extends ConsumerState<_BaseSalaryTab>
    with AutomaticKeepAliveClientMixin {
  String _monthKey = Fmt.monthKey(DateTime.now());
  String _search = '';
  bool _loading = true;
  String? _error;
  bool _isLocked = false;
  num _standardDays = 26;
  List<Map<String, dynamic>> _rows = [];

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
      final res = await ref.read(apiClientProvider).get(
        '/salaries/base',
        query: {'month_key': _monthKey},
      );
      final map = Map<String, dynamic>.from(res as Map);
      final list = (map['rows'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _isLocked = map['is_locked'] == true;
        _standardDays = (map['standard_days'] as num?) ?? 26;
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

  Future<void> _openHistory(Map<String, dynamic> row) async {
    final empId = row['employee_id'];
    final name = row['full_name']?.toString() ?? 'Nhân viên';
    final code = row['employee_code']?.toString() ?? '';
    final api = ref.read(apiClientProvider);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        maxChildSize: 0.88,
        builder: (_, scrollCtrl) => FutureBuilder<dynamic>(
          future: api.get('/salaries/history', query: {'employee_id': empId}),
          builder: (ctx, snap) {
            final c = ctx.c;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lịch sử lương — $name', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                  const SizedBox(height: 2),
                  Text('Mã NV: $code', style: TextStyle(fontSize: 12.5, color: c.muted)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                            ? HLEmptyState(icon: LucideIcons.circleAlert, title: 'Không tải được lịch sử', subtitle: snap.error.toString())
                            : Builder(builder: (_) {
                                final items = (snap.data as List? ?? const [])
                                    .map((e) => Map<String, dynamic>.from(e as Map))
                                    .toList();
                                if (items.isEmpty) {
                                  return const HLEmptyState(icon: LucideIcons.history, title: 'Chưa có lịch sử lương');
                                }
                                return ListView.separated(
                                  controller: scrollCtrl,
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final h = items[i];
                                    return HLCard(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  Fmt.monthLabel(h['month_key']?.toString() ?? ''),
                                                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Phụ cấp: ${Fmt.vnd(h['allowance'] as num?)} · Hệ số: ${Fmt.numStr(h['salary_coefficient'] as num?)}',
                                                  style: TextStyle(fontSize: 12, color: c.muted),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            Fmt.vnd(h['base_salary'] as num?),
                                            style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final user = ref.watch(authProvider).user;
    final filtered = _rows.where((r) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return (r['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['employee_code']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['department']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    final totalBase = filtered.fold<num>(0, (s, r) => s + ((r['base_salary'] as num?) ?? 0));
    final totalAllow = filtered.fold<num>(0, (s, r) => s + ((r['allowance'] as num?) ?? 0));

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 108),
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
              HLChip('Công chuẩn: ${Fmt.numStr(_standardDays)}', tone: _isLocked ? Tone.warn : Tone.primary),
            ],
          ),
          if (user != null && user.isManager) ...[
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Tìm mã NV, họ tên, bộ phận...',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ],
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            HLErrorState(message: _error!, onRetry: _load)
          else if (filtered.isEmpty)
            const HLEmptyState(icon: LucideIcons.wallet, title: 'Chưa có dữ liệu lương tháng này')
          else ...[
            Row(
              children: [
                Expanded(
                  child: HLKpiCard(
                    label: 'Tổng lương CB',
                    value: Fmt.compactVnd(totalBase),
                    sub: '${filtered.length} nhân sự',
                    icon: LucideIcons.banknote,
                    tone: Tone.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HLKpiCard(
                    label: 'Tổng phụ cấp',
                    value: Fmt.compactVnd(totalAllow),
                    sub: _isLocked ? 'Đã khóa sổ' : 'Đang mở kỳ',
                    icon: LucideIcons.wallet,
                    tone: Tone.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final r in filtered) ...[
              HLCard(
                onTap: () => _openHistory(r),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r['full_name']?.toString() ?? '—',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${r['employee_code'] ?? ''} · ${r['department'] ?? 'Chưa phân bộ phận'}',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Fmt.vnd(r['base_salary'] as num?),
                          style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PC: ${Fmt.vnd(r['allowance'] as num?)}',
                          style: TextStyle(fontSize: 11.5, color: c.success, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2: Tạm ứng / Khoản vay
// ─────────────────────────────────────────────────────────────────────────────
class _LoansTab extends ConsumerStatefulWidget {
  const _LoansTab();

  @override
  ConsumerState<_LoansTab> createState() => _LoansTabState();
}

class _LoansTabState extends ConsumerState<_LoansTab>
    with AutomaticKeepAliveClientMixin {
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
          .map((e) => Map<String, dynamic>.from(e as Map))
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

  void _openInstallments(Map<String, dynamic> loan) {
    final api = ref.read(apiClientProvider);
    final id = loan['id'];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => FutureBuilder<dynamic>(
          future: api.get('/salaries/loans/$id/installments'),
          builder: (ctx, snap) {
            final c = ctx.c;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lịch khấu trừ — ${loan['full_name'] ?? ''}',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tổng ứng: ${Fmt.vnd(loan['total_amount'] as num?)} · Còn lại: ${Fmt.vnd(loan['remaining'] as num?)}',
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                            ? HLEmptyState(icon: LucideIcons.circleAlert, title: 'Không tải được kỳ trả', subtitle: snap.error.toString())
                            : Builder(builder: (_) {
                                final rows = (snap.data as List? ?? const [])
                                    .map((e) => Map<String, dynamic>.from(e as Map))
                                    .toList();
                                if (rows.isEmpty) {
                                  return const HLEmptyState(icon: LucideIcons.calendar, title: 'Chưa có lịch trả góp');
                                }
                                return ListView.separated(
                                  controller: scrollCtrl,
                                  itemCount: rows.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final it = rows[i];
                                    final paid = it['paid'] == true;
                                    return HLCard(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Kỳ ${it['installment_no'] ?? (i + 1)} · ${Fmt.monthLabel(it['month_key']?.toString() ?? '')}',
                                                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                                                ),
                                                if ((it['notes']?.toString() ?? '').isNotEmpty)
                                                  Text(it['notes'].toString(), style: TextStyle(fontSize: 11.5, color: c.muted)),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(Fmt.vnd(it['amount'] as num?), style: AppTheme.num(size: 13.5, color: c.text)),
                                              const SizedBox(height: 3),
                                              HLChip(paid ? 'Đã trừ' : 'Chưa trừ', tone: paid ? Tone.success : Tone.warn),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    final totalRemaining = _loans.fold<num>(0, (s, l) => s + ((l['remaining'] as num?) ?? 0));
    final activeCount = _loans.where((l) => (l['status']?.toString() ?? '').toLowerCase() != 'paid').length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
        children: [
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            HLErrorState(message: _error!, onRetry: _load)
          else if (_loans.isEmpty)
            const HLEmptyState(icon: LucideIcons.banknote, title: 'Không có khoản tạm ứng nào')
          else ...[
            Row(
              children: [
                Expanded(
                  child: HLKpiCard(
                    label: 'Dư nợ còn lại',
                    value: Fmt.compactVnd(totalRemaining),
                    sub: '${_loans.length} phiếu ứng',
                    icon: LucideIcons.wallet,
                    tone: Tone.warn,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HLKpiCard(
                    label: 'Đang khấu trừ',
                    value: '$activeCount',
                    sub: 'Khoản chưa tất toán',
                    icon: LucideIcons.clock,
                    tone: Tone.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final l in _loans) ...[
              Builder(builder: (_) {
                final status = (l['status']?.toString() ?? '').toLowerCase();
                final done = status == 'paid' || ((l['remaining'] as num?) ?? 0) <= 0;
                return HLCard(
                  onTap: () => _openInstallments(l),
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l['full_name'] ?? '—'} (${l['employee_code'] ?? ''})',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                            ),
                          ),
                          HLChip(done ? 'Đã tất toán' : 'Đang trừ', tone: done ? Tone.success : Tone.warn),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Ngày ứng: ${Fmt.dateVn(l['loan_date']?.toString())}', style: TextStyle(fontSize: 12, color: c.muted)),
                          Text('Tổng: ${Fmt.vnd(l['total_amount'] as num?)}', style: AppTheme.num(size: 13, color: c.textSub)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Đã trả: ${Fmt.vnd(l['paid_amount'] as num?)}', style: TextStyle(fontSize: 12, color: c.success)),
                          Text('Còn: ${Fmt.vnd(l['remaining'] as num?)}', style: AppTheme.num(size: 13.5, weight: FontWeight.w800, color: done ? c.success : c.danger)),
                        ],
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3: Tiền ăn theo tháng
// ─────────────────────────────────────────────────────────────────────────────
class _MealAllowanceTab extends ConsumerStatefulWidget {
  const _MealAllowanceTab();

  @override
  ConsumerState<_MealAllowanceTab> createState() => _MealAllowanceTabState();
}

class _MealAllowanceTabState extends ConsumerState<_MealAllowanceTab>
    with AutomaticKeepAliveClientMixin {
  String _monthKey = Fmt.monthKey(DateTime.now());
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _rows = [];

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
    final parts = _monthKey.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final lastDay = DateTime(y, m + 1, 0).day;
    final startDate = '$_monthKey-01';
    final endDate = '$_monthKey-${lastDay.toString().padLeft(2, '0')}';

    try {
      final res = await ref.read(apiClientProvider).get(
        '/meal-allowance',
        query: {'start_date': startDate, 'end_date': endDate},
      );
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(map['summary'] as Map? ?? const {});
        _rows = (map['rows'] as List? ?? const [])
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 108),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: HLMonthBar(
              monthKey: _monthKey,
              onChanged: (m) {
                setState(() => _monthKey = m);
                _load();
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            HLErrorState(message: _error!, onRetry: _load)
          else if (_rows.isEmpty)
            const HLEmptyState(icon: LucideIcons.utensils, title: 'Chưa có dữ liệu tiền ăn kỳ này')
          else ...[
            Row(
              children: [
                Expanded(
                  child: HLKpiCard(
                    label: 'Tổng tiền ăn',
                    value: Fmt.compactVnd(_summary['total_meal'] as num?),
                    sub: '${_summary['total_employees'] ?? _rows.length} nhân sự',
                    icon: LucideIcons.utensils,
                    tone: Tone.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HLKpiCard(
                    label: 'Ngày đi làm',
                    value: Fmt.numStr(_summary['total_work_days'] as num?),
                    sub: 'Ca đêm: ${Fmt.numStr(_summary['total_night_shifts'] as num?)}',
                    icon: LucideIcons.calendar,
                    tone: Tone.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final r in _rows) ...[
              HLCard(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r['full_name']?.toString() ?? '—', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                          const SizedBox(height: 3),
                          Text(
                            '${r['employee_code'] ?? ''} · ${Fmt.numStr(r['work_days'] as num?)} công · ${Fmt.numStr(r['meal_count'] as num?)} suất',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      Fmt.vnd(r['total_meal'] as num?),
                      style: AppTheme.num(size: 14, weight: FontWeight.w800, color: c.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 4: Tổng hợp phép năm
// ─────────────────────────────────────────────────────────────────────────────
class _LeaveSummaryTab extends ConsumerStatefulWidget {
  const _LeaveSummaryTab();

  @override
  ConsumerState<_LeaveSummaryTab> createState() => _LeaveSummaryTabState();
}

class _LeaveSummaryTabState extends ConsumerState<_LeaveSummaryTab>
    with AutomaticKeepAliveClientMixin {
  int _year = DateTime.now().year;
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/leave/summary', query: {'year': _year});
      final list = (res as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => FutureBuilder<dynamic>(
          future: api.get('/leave/details/$empId', query: {'year': _year}),
          builder: (ctx, snap) {
            final c = ctx.c;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Chi tiết ngày nghỉ $_year — ${row['full_name'] ?? ''}',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                  const SizedBox(height: 4),
                  Text(
                    'Phép năm: ${Fmt.numStr(row['used'] as num?)}/${Fmt.numStr(row['entitlement'] as num?)} · Còn: ${Fmt.numStr(row['remaining'] as num?)}',
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: snap.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : snap.hasError
                            ? HLEmptyState(icon: LucideIcons.circleAlert, title: 'Không tải được chi tiết', subtitle: snap.error.toString())
                            : Builder(builder: (_) {
                                final items = (snap.data as List? ?? const [])
                                    .map((e) => Map<String, dynamic>.from(e as Map))
                                    .toList();
                                if (items.isEmpty) {
                                  return const HLEmptyState(icon: LucideIcons.calendar, title: 'Chưa có ngày nghỉ phép trong năm');
                                }
                                return ListView.separated(
                                  controller: scrollCtrl,
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final d = items[i];
                                    return HLCard(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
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
                                          HLChip(d['shift_code']?.toString() ?? 'P', tone: Tone.primary),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.c;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 108),
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() => _year -= 1);
                        _load();
                      },
                      icon: Icon(LucideIcons.chevronLeft, size: 18, color: c.textSub),
                    ),
                    Text('Năm $_year', style: AppTheme.num(size: 13.5, weight: FontWeight.w700, color: c.text)),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() => _year += 1);
                        _load();
                      },
                      icon: Icon(LucideIcons.chevronRight, size: 18, color: c.textSub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            HLErrorState(message: _error!, onRetry: _load)
          else if (_rows.isEmpty)
            const HLEmptyState(icon: LucideIcons.calendar, title: 'Chưa có dữ liệu phép năm')
          else
            for (final r in _rows) ...[
              HLCard(
                onTap: () => _openDetails(r),
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r['full_name']?.toString() ?? '—', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                          const SizedBox(height: 3),
                          Text(
                            '${r['employee_code'] ?? ''} · Đã dùng: ${Fmt.numStr(r['used'] as num?)}/${Fmt.numStr(r['entitlement'] as num?)} · Vắng KP: ${Fmt.numStr(r['absent_days'] as num?)}',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Còn lại', style: TextStyle(fontSize: 10.5, color: c.muted)),
                        Text(
                          '${Fmt.numStr(r['remaining'] as num?)} ngày',
                          style: AppTheme.num(
                            size: 14,
                            weight: FontWeight.w800,
                            color: ((r['remaining'] as num?) ?? 0) > 0 ? c.success : c.warn,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}
