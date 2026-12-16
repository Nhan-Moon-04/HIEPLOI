import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class HLCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const HLCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final box = Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Sp.rCard),
        border: Border.all(color: c.border, width: 0.9),
        boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Sp.rCard),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

class HLKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Tone tone;
  final VoidCallback? onTap;

  const HLKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    this.tone = Tone.primary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = context.toneColor(tone);
    final soft = context.toneSoft(tone);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Sp.rCard),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Sp.rCard),
            border: Border.all(color: c.border, width: 0.9),
            boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 10, offset: const Offset(0, 3))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 2.5, color: fg),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: c.muted,
                            ),
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: soft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon, size: 15, color: fg),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.num(size: 21, weight: FontWeight.w800, color: c.text),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: c.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HLChip extends StatelessWidget {
  final String text;
  final Tone tone;

  const HLChip(this.text, {super.key, this.tone = Tone.neutral});

  @override
  Widget build(BuildContext context) {
    final fg = context.toneColor(tone);
    final bg = context.toneSoft(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Sp.rChip),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class HLMonthBar extends StatelessWidget {
  final String monthKey;
  final ValueChanged<String> onChanged;
  final bool isLocked;

  const HLMonthBar({
    super.key,
    required this.monthKey,
    required this.onChanged,
    this.isLocked = false,
  });

  void _shift(int delta) {
    final parts = monthKey.split('-');
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? DateTime.now().month;
    final dt = DateTime(y, m + delta, 1);
    onChanged(Fmt.monthKey(dt));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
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
            onPressed: () => _shift(-1),
            icon: Icon(LucideIcons.chevronLeft, size: 18, color: c.textSub),
            tooltip: 'Tháng trước',
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.calendar, size: 14, color: c.primary),
              const SizedBox(width: 6),
              Text(
                Fmt.monthLabel(monthKey),
                style: AppTheme.num(size: 13.5, weight: FontWeight.w700, color: c.text),
              ),
              if (isLocked) ...[
                const SizedBox(width: 6),
                Icon(LucideIcons.lock, size: 13, color: c.warn),
              ],
            ],
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => _shift(1),
            icon: Icon(LucideIcons.chevronRight, size: 18, color: c.textSub),
            tooltip: 'Tháng sau',
          ),
        ],
      ),
    );
  }
}

class HLSectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const HLSectionTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: context.c.text,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class HLEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const HLEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: c.subtle,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 26, color: c.muted),
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.text)),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: c.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

class HLErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const HLErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.circleAlert, size: 40, color: c.danger),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: c.textSub)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: 16),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}
