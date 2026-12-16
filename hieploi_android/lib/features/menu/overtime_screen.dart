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
  String _monthKey = Fmt.monthKey(DateTime.now());
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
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
      final res = await ref.read(apiClientProvider).get('/overtime', query: {'month_key': _monthKey});
      final map = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(map['summary'] as Map? ?? const {});
        _rows = (map['rows'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((r) => ((r['total_ot_hours'] as num?) ?? 0) > 0)
            .toList()
          ..sort((a, b) => ((b['total_ot_hours'] as num?) ?? 0).compareTo((a['total_ot_hours'] as num?) ?? 0));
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
      appBar: AppBar(title: const Text('Theo dõi tăng ca')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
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
            else ...[
              Row(
                children: [
                  Expanded(
                    child: HLKpiCard(
                      label: 'Tổng giờ tăng ca',
                      value: '${Fmt.numStr(_summary['total_ot_hours'] as num?)}h',
                      sub: '${_summary['employees_with_ot'] ?? _rows.length} nhân sự có OT',
                      icon: LucideIcons.clock,
                      tone: Tone.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: HLKpiCard(
                      label: 'OT CN / Lễ',
                      value: '${Fmt.numStr(((_summary['total_ot_sunday'] as num?) ?? 0) + ((_summary['total_ot_holiday'] as num?) ?? 0))}h',
                      sub: 'Thường: ${Fmt.numStr(_summary['total_ot_normal'] as num?)}h',
                      icon: LucideIcons.calendar,
                      tone: Tone.warn,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_rows.isEmpty)
                const HLEmptyState(icon: LucideIcons.clock, title: 'Chưa phát sinh giờ tăng ca trong kỳ')
              else
                for (final r in _rows) ...[
                  HLCard(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r['full_name']?.toString() ?? '—',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                              const SizedBox(height: 3),
                              Text(
                                'Thường: ${Fmt.numStr(r['total_ot_normal'] as num?)}h · CN: ${Fmt.numStr(r['total_ot_sunday'] as num?)}h · Lễ: ${Fmt.numStr(r['total_ot_holiday'] as num?)}h',
                                style: TextStyle(fontSize: 11.5, color: c.muted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${Fmt.numStr(r['total_ot_hours'] as num?)}h',
                          style: AppTheme.num(size: 15, weight: FontWeight.w800, color: c.primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          ],
        ),
      ),
    );
  }
}
