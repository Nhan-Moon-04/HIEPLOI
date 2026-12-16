import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';

class UnionScreen extends ConsumerStatefulWidget {
  const UnionScreen({super.key});

  @override
  ConsumerState<UnionScreen> createState() => _UnionScreenState();
}

class _UnionScreenState extends ConsumerState<UnionScreen> {
  int _year = DateTime.now().year;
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
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: const Text('Quỹ Công đoàn')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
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
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              HLErrorState(message: _error!, onRetry: _load)
            else ...[
              Row(
                children: [
                  Expanded(
                    child: HLKpiCard(
                      label: 'Quỹ ngân hàng',
                      value: Fmt.compactVnd(_summary['bank_balance'] as num?),
                      sub: 'Thu: ${Fmt.compactVnd(_summary['bank_deposit'] as num?)}',
                      icon: LucideIcons.landmark,
                      tone: Tone.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: HLKpiCard(
                      label: 'Quỹ tiền mặt',
                      value: Fmt.compactVnd(_summary['cash_balance'] as num?),
                      sub: '${_summary['total_members'] ?? 0} đoàn viên',
                      icon: LucideIcons.banknote,
                      tone: Tone.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              HLSectionTitle('Giao dịch gần đây (${_txs.length})'),
              const SizedBox(height: 8),
              if (_txs.isEmpty)
                const HLEmptyState(icon: LucideIcons.landmark, title: 'Chưa có giao dịch công đoàn năm này')
              else
                for (final t in _txs) ...[
                  Builder(builder: (_) {
                    final dep = (t['deposit'] as num?) ?? 0;
                    final wdr = (t['withdrawal'] as num?) ?? 0;
                    final isIn = dep >= wdr;
                    return HLCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t['description']?.toString() ?? 'Giao dịch',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.text)),
                                const SizedBox(height: 3),
                                Text(
                                  '${Fmt.dateVn(t['transaction_date']?.toString())} · ${t['transaction_type'] ?? ''}',
                                  style: TextStyle(fontSize: 11.5, color: c.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${isIn ? '+' : '-'}${Fmt.vnd(isIn ? dep : wdr)}',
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
                  const SizedBox(height: 8),
                ],
            ],
          ],
        ),
      ),
    );
  }
}
