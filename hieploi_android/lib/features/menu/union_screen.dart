import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';

class UnionScreen extends ConsumerStatefulWidget {
  const UnionScreen({super.key});

  @override
  ConsumerState<UnionScreen> createState() => _UnionScreenState();
}

class _UnionScreenState extends ConsumerState<UnionScreen> {
  int _year = DateTime.now().year;
  String _filter = 'all'; // all | in | out
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _txs = [];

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
    final api = ref.read(apiClientProvider);
    try {
      final results = await Future.wait([
        api.get('/union/summary', query: {'year': _year}),
        api.get('/union/transactions', query: {'year': _year}),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(results[0] as Map? ?? const {});
        _txs = (results[1] as List? ?? const [])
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

  String _money(dynamic v, bool hide, {bool compact = false}) {
    if (hide) return '••••••';
    return compact ? Fmt.compactVnd(v) : Fmt.vnd(v);
  }

  bool _isDeposit(Map<String, dynamic> t) {
    final dep = Fmt.toDouble(t['deposit']);
    final wdr = Fmt.toDouble(t['withdrawal']);
    return dep >= wdr;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hide = ref.watch(appearanceProvider.select((s) => s.hideAmounts));

    final inTxs = _txs.where(_isDeposit).toList();
    final outTxs = _txs.where((t) => !_isDeposit(t)).toList();
    final filtered = switch (_filter) {
      'in' => inTxs,
      'out' => outTxs,
      _ => _txs,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quỹ Công đoàn'),
        actions: [
          IconButton(
            onPressed: () => ref.read(appearanceProvider.notifier).toggleHideAmounts(),
            icon: Icon(hide ? LucideIcons.eyeOff : LucideIcons.eye, size: 19),
            tooltip: hide ? 'Hiện số tiền' : 'Ẩn số tiền',
          ),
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
                child: Row(
                  children: [
                    HLYearBar(
                      year: _year,
                      onChanged: (y) {
                        setState(() => _year = y);
                        _load();
                      },
                    ),
                    const Spacer(),
                    StatusChip('${_txs.length} giao dịch', tone: Tone.neutral, dense: true),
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
                      label: 'Quỹ ngân hàng',
                      value: _money(_summary['bank_balance'], hide, compact: true),
                      sub: 'Số dư hiện tại',
                      icon: LucideIcons.landmark,
                      tone: Tone.primary,
                    ),
                    MetricTile(
                      label: 'Quỹ tiền mặt',
                      value: _money(_summary['cash_balance'], hide, compact: true),
                      sub: 'Tại thủ quỹ',
                      icon: LucideIcons.banknote,
                      tone: Tone.success,
                    ),
                    MetricTile(
                      label: 'Tổng thu NH',
                      value: _money(_summary['bank_deposit'], hide, compact: true),
                      sub: 'Trong năm $_year',
                      icon: LucideIcons.trendingUp,
                      tone: Tone.accent,
                    ),
                    MetricTile(
                      label: 'Đoàn viên',
                      value: '${Fmt.toInt(_summary['total_members'])}',
                      sub: 'Tham gia quỹ',
                      icon: LucideIcons.users,
                      tone: Tone.warn,
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                XFilterChips<String>(
                  options: const [
                    ('all', 'Tất cả'),
                    ('in', 'Khoản thu'),
                    ('out', 'Khoản chi'),
                  ],
                  selected: _filter,
                  counts: {
                    'all': _txs.length,
                    'in': inTxs.length,
                    'out': outTxs.length,
                  },
                  onChanged: (v) => setState(() => _filter = v),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  const XEmpty(icon: LucideIcons.landmark, title: 'Chưa có giao dịch công đoàn năm này')
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        for (final t in filtered) ...[
                          Builder(builder: (_) {
                            final dep = Fmt.toDouble(t['deposit']);
                            final wdr = Fmt.toDouble(t['withdrawal']);
                            final isIn = dep >= wdr;
                            final amount = isIn ? dep : wdr;
                            return XCard(
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: isIn ? c.successSoft : c.dangerSoft,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Icon(
                                      isIn ? LucideIcons.arrowDownLeft : LucideIcons.arrowUpRight,
                                      size: 18,
                                      color: isIn ? c.success : c.danger,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t['description']?.toString() ?? 'Giao dịch',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.text),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${Fmt.dateVn(t['transaction_date']?.toString())}${(t['transaction_type']?.toString().isNotEmpty == true) ? ' · ${t['transaction_type']}' : ''}',
                                          style: TextStyle(fontSize: 11.5, color: c.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    hide ? '••••••' : '${isIn ? '+' : '-'}${Fmt.vnd(amount)}',
                                    style: AppTheme.num(
                                      size: 13.5,
                                      weight: FontWeight.w800,
                                      color: isIn ? c.success : c.danger,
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
