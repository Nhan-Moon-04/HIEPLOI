import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

// ═════════════════════════ Navigation & Feedback ═════════════════════════

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(CupertinoPageRoute(builder: (_) => page));

class XConstrainedBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final bool shrinkHeight;
  const XConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 1040,
    this.shrinkHeight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: shrinkHeight ? 1.0 : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Subtle tactile press wrapper with haptic feedback (matches IMEX N / XNK Android).
class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.965,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              setState(() => _down = false);
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: (_down && !reduce) ? widget.scale : 1.0,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 115),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  if (error) HapticFeedback.mediumImpact();
  final c = context.c;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(
          error ? LucideIcons.circleAlert : LucideIcons.circleCheck,
          size: 18,
          color: error ? c.danger : c.success,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ]),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      duration: Duration(milliseconds: error ? 4200 : 2600),
    ));
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Xác nhận',
  String cancelLabel = 'Huỷ',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: ctx.tt.titleMedium),
      content: Text(message, style: ctx.tt.bodyMedium?.copyWith(color: ctx.c.textSub)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cancelLabel)),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: ctx.c.danger, foregroundColor: ctx.c.onDanger)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Crisp keyboard-aware bottom sheet with header bar & close button (XNK style).
Future<T?> showXSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? trailing,
  required Widget Function(BuildContext ctx) builder,
  bool expand = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 580),
    builder: (ctx) {
      final body = Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: ctx.tt.titleMedium?.copyWith(fontSize: 16.5)),
                    if (subtitle != null && subtitle.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle, style: ctx.tt.bodySmall?.copyWith(color: ctx.c.muted)),
                      ),
                  ]),
                ),
                if (trailing != null) ...[
                  trailing,
                  const SizedBox(width: 8),
                ],
                Material(
                  color: ctx.c.subtle,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(ctx),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(LucideIcons.x, size: 17, color: ctx.c.textSub),
                    ),
                  ),
                ),
              ]),
            ),
            Divider(color: ctx.c.border, height: 1),
            Flexible(fit: expand ? FlexFit.tight : FlexFit.loose, child: builder(ctx)),
          ],
        ),
      );
      return expand
          ? FractionallySizedBox(heightFactor: 0.9, child: body)
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
              child: body,
            );
    },
  );
}

// ═════════════════════════ Surfaces & Layout ═════════════════════════

/// Brand monogram badge ("HL" with jade dot matching launcher icon).
class BrandBadge extends StatelessWidget {
  final double size;
  final bool translucent;

  const BrandBadge({super.key, this.size = 44, this.translucent = false});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final radius = size * 0.30;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: translucent ? Colors.white.withValues(alpha: 0.18) : null,
        gradient: translucent
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: c.primaryGradient,
              ),
        borderRadius: BorderRadius.circular(radius),
        border: translucent ? Border.all(color: Colors.white.withValues(alpha: 0.32), width: 1.2) : null,
        boxShadow: translucent
            ? null
            : [BoxShadow(color: c.primary.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'HL',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.39,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              height: 1,
            ),
          ),
          Positioned(
            top: size * 0.17,
            right: size * 0.16,
            child: Container(
              width: size * 0.14,
              height: size * 0.14,
              decoration: const BoxDecoration(
                color: Color(0xFF34D399),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Deterministic soft-tinted initials avatar.
class XAvatar extends StatelessWidget {
  final String name;
  final double radius;
  final Tone? tone;

  const XAvatar({super.key, required this.name, this.radius = 20, this.tone});

  static const _palette = [
    (Color(0xFF1A6BFF), Color(0xFFE8F1FF), Color(0xFF15294A)),
    (Color(0xFF00A86B), Color(0xFFE7F8F1), Color(0xFF0D2E25)),
    (Color(0xFF6D28D9), Color(0xFFF2EDFE), Color(0xFF251E46)),
    (Color(0xFFD97706), Color(0xFFFEF5E7), Color(0xFF33260E)),
    (Color(0xFF0D9488), Color(0xFFE6F7F5), Color(0xFF0D2D2B)),
    (Color(0xFFE11D48), Color(0xFFFEECEE), Color(0xFF3A1622)),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Color fg;
    Color bg;
    if (tone != null) {
      fg = context.toneColor(tone!);
      bg = context.toneSoft(tone!);
    } else {
      var hash = 0;
      for (final ch in name.codeUnits) {
        hash = ch + ((hash << 5) - hash);
      }
      final entry = _palette[hash.abs() % _palette.length];
      fg = dark ? Color.lerp(entry.$1, Colors.white, 0.25)! : entry.$1;
      bg = dark ? entry.$3 : entry.$2;
    }

    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Text(
        Fmt.initials(name),
        style: TextStyle(
          color: fg,
          fontSize: radius * 0.68,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}

/// Modern Soft-Depth Elevated Card (`rCard: 20`, airy ambient shadow, whisper border).
class XCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? accent;
  final Color? color;

  const XCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.margin,
    this.accent,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final defaultPad = c.compact ? const EdgeInsets.all(12) : const EdgeInsets.all(15);
    final effectivePad = padding ?? defaultPad;
    final radius = c.compact ? 16.0 : Sp.rCard;

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: accent != null
                  ? accent!.withValues(alpha: context.isDark ? 0.16 : 0.08)
                  : c.cardShadow,
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: color ?? c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(
              color: accent != null
                  ? accent!.withValues(alpha: context.isDark ? 0.34 : 0.22)
                  : c.border.withValues(alpha: context.isDark ? 0.9 : 0.65),
              width: accent != null ? 1.0 : 0.8,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            splashColor: c.primary.withValues(alpha: 0.07),
            highlightColor: c.primary.withValues(alpha: 0.03),
            child: Padding(padding: effectivePad, child: child),
          ),
        ),
      ),
    );
  }
}

/// Titled section group matching IMEX N / XNK Android.
class XSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final bool boxed;
  final EdgeInsetsGeometry padding;

  const XSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.boxed = true,
    this.padding = const EdgeInsets.only(top: 18),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: context.tt.titleMedium?.copyWith(color: c.text)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!, style: context.tt.bodySmall?.copyWith(color: c.muted)),
                  ),
              ]),
            ),
            ?trailing,
          ]),
        ),
        boxed ? XCard(padding: EdgeInsets.zero, child: child) : child,
      ]),
    );
  }
}

class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool numeric;
  final bool copyable;

  const InfoRow(
    this.label,
    this.value, {
    super.key,
    this.valueColor,
    this.numeric = false,
    this.copyable = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final v = value.trim().isEmpty ? '—' : value;
    final style = numeric
        ? AppTheme.num(size: 13.5, weight: FontWeight.w700, color: valueColor ?? c.text)
        : context.tt.bodyMedium?.copyWith(color: valueColor ?? c.text, fontWeight: FontWeight.w600);
    return InkWell(
      onLongPress: copyable && v != '—'
          ? () {
              Clipboard.setData(ClipboardData(text: v));
              showSnack(context, 'Đã sao chép "$v"');
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 100, maxWidth: 138),
            child: Text(label, style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 13)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(v, style: style, textAlign: TextAlign.right)),
        ]),
      ),
    );
  }
}

class InfoList extends StatelessWidget {
  final List<Widget> rows;
  const InfoList(this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) items.add(Divider(height: 1, indent: 16, endIndent: 16, color: context.c.border));
      items.add(rows[i]);
    }
    return Column(children: items);
  }
}

class XListRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  const XListRow({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.showChevron = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final col = iconColor ?? c.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: col.withValues(alpha: context.isDark ? 0.18 : 0.11),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: col),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: c.text),
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12),
                  ),
                ),
            ]),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
          if (showChevron) ...[
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
          ],
        ]),
      ),
    );
  }
}

// ═════════════════════════ Chips, Segments & Tabs ═════════════════════════

class StatusChip extends StatelessWidget {
  final String label;
  final Tone tone;
  final IconData? icon;
  final bool dense;

  const StatusChip(this.label, {super.key, this.tone = Tone.neutral, this.icon, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final fg = context.toneColor(tone);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8.5 : 10.5, vertical: dense ? 3.5 : 5),
      decoration: BoxDecoration(
        color: context.toneSoft(tone),
        borderRadius: BorderRadius.circular(Sp.rPill),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: dense ? 11.5 : 13, color: fg), const SizedBox(width: 4)],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: dense ? 11.5 : 12, fontWeight: FontWeight.w700, color: fg, height: 1.15),
          ),
        ),
      ]),
    );
  }
}

class XFilterChips<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;
  final Map<T, int>? counts;

  const XFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.counts,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: padding,
      child: Row(children: [
        for (final o in options) ...[
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(o.$1);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: o.$1 == selected ? c.primary : c.surface,
                borderRadius: BorderRadius.circular(Sp.rPill),
                border: Border.all(
                  color: o.$1 == selected ? c.primary : c.border.withValues(alpha: 0.9),
                  width: 0.9,
                ),
                boxShadow: o.$1 == selected
                    ? [BoxShadow(color: c.primary.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 3))]
                    : [BoxShadow(color: c.cardShadow, blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  o.$2,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: o.$1 == selected ? FontWeight.w700 : FontWeight.w600,
                    color: o.$1 == selected ? c.onPrimary : c.textSub,
                  ),
                ),
                if (counts?[o.$1] != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: o.$1 == selected ? c.onPrimary.withValues(alpha: 0.22) : c.subtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${counts![o.$1]}',
                      style: AppTheme.num(
                        size: 11,
                        weight: FontWeight.w700,
                        color: o.$1 == selected ? c.onPrimary : c.muted,
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }
}

class XSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  const XSegmented({super.key, required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(children: [
        for (final o in options)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (o.$1 != selected) {
                  HapticFeedback.selectionClick();
                  onChanged(o.$1);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                decoration: BoxDecoration(
                  color: o.$1 == selected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: o.$1 == selected
                      ? [BoxShadow(color: c.cardShadow, blurRadius: 8, offset: const Offset(0, 2))]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  o.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: o.$1 == selected ? FontWeight.w700 : FontWeight.w600,
                    color: o.$1 == selected ? c.primary : c.textSub,
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Modern scrollable Pill TabBar (zero label clipping, exact XNK Android style).
class XPillTabBar extends StatelessWidget implements PreferredSizeWidget {
  final List<Widget> tabs;
  final TabController? controller;
  final bool isScrollable;

  const XPillTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.isScrollable = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(50);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 50,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      color: c.canvas,
      child: TabBar(
        controller: controller,
        isScrollable: isScrollable,
        tabAlignment: isScrollable ? TabAlignment.start : TabAlignment.fill,
        splashBorderRadius: BorderRadius.circular(Sp.rPill),
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        labelPadding: const EdgeInsets.symmetric(horizontal: 16),
        padding: EdgeInsets.zero,
        indicator: BoxDecoration(
          color: c.primary,
          borderRadius: BorderRadius.circular(Sp.rPill),
          boxShadow: [
            BoxShadow(color: c.primary.withValues(alpha: 0.24), blurRadius: 10, offset: const Offset(0, 3)),
          ],
        ),
        labelColor: c.onPrimary,
        unselectedLabelColor: c.textSub,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        tabs: tabs,
      ),
    );
  }
}

// ═════════════════════════ Metrics & Period Pickers ═════════════════════════

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final Tone? tone;
  final IconData? icon;
  final VoidCallback? onTap;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.tone,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = tone == null ? c.text : context.toneColor(tone!);
    final badgeBg = tone == null ? c.subtle : context.toneSoft(tone!);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Sp.rCard),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            if (icon != null) ...[
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, size: 14, color: tone == null ? c.textSub : fg),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppTheme.num(size: 19, weight: FontWeight.w800, color: fg)),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 11.5),
            ),
          ],
        ]),
      ),
    );
  }
}

class MetricGrid extends StatelessWidget {
  final List<MetricTile> tiles;
  const MetricGrid(this.tiles, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return XCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(builder: (ctx, box) {
        final cols = (box.maxWidth >= 560 && tiles.length >= 4) ? 4 : 2;
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += cols) {
          if (i > 0) rows.add(Divider(height: 1, color: c.border));
          final rowChildren = <Widget>[];
          for (var j = 0; j < cols; j++) {
            if (j > 0) rowChildren.add(VerticalDivider(width: 1, color: c.border));
            rowChildren.add(Expanded(child: i + j < tiles.length ? tiles[i + j] : const SizedBox()));
          }
          rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: rowChildren)));
        }
        return Column(children: rows);
      }),
    );
  }
}

class HLMonthBar extends StatelessWidget {
  final String monthKey;
  final ValueChanged<String> onChanged;
  final bool isLocked;
  final bool onDark;

  const HLMonthBar({
    super.key,
    required this.monthKey,
    required this.onChanged,
    this.isLocked = false,
    this.onDark = false,
  });

  void _shift(int delta) {
    HapticFeedback.selectionClick();
    final parts = monthKey.split('-');
    if (parts.length != 2) return;
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? DateTime.now().month;
    final next = DateTime(y, m + delta, 1);
    onChanged(Fmt.monthKey(next));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bg = onDark ? Colors.white.withValues(alpha: 0.16) : c.surface;
    final fg = onDark ? Colors.white : c.text;
    final subFg = onDark ? Colors.white.withValues(alpha: 0.85) : c.textSub;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Sp.rPill),
        border: onDark ? Border.all(color: Colors.white.withValues(alpha: 0.25), width: 0.8) : Border.all(color: c.border, width: 0.9),
        boxShadow: onDark ? null : [BoxShadow(color: c.cardShadow, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          onPressed: () => _shift(-1),
          icon: Icon(LucideIcons.chevronLeft, size: 17, color: subFg),
          tooltip: 'Tháng trước',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.calendar, size: 13.5, color: onDark ? Colors.white : c.primary),
            const SizedBox(width: 6),
            Text(
              Fmt.monthLabel(monthKey),
              style: AppTheme.num(size: 13, weight: FontWeight.w700, color: fg),
            ),
            if (isLocked) ...[
              const SizedBox(width: 5),
              Icon(LucideIcons.lock, size: 12.5, color: onDark ? const Color(0xFFFBBF24) : c.warn),
            ],
          ]),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          onPressed: () => _shift(1),
          icon: Icon(LucideIcons.chevronRight, size: 17, color: subFg),
          tooltip: 'Tháng sau',
        ),
      ]),
    );
  }
}

class HLYearBar extends StatelessWidget {
  final int year;
  final ValueChanged<int> onChanged;

  const HLYearBar({super.key, required this.year, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Sp.rPill),
        border: Border.all(color: c.border, width: 0.9),
        boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          onPressed: () {
            HapticFeedback.selectionClick();
            onChanged(year - 1);
          },
          icon: Icon(LucideIcons.chevronLeft, size: 17, color: c.textSub),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.calendarDays, size: 13.5, color: c.primary),
            const SizedBox(width: 6),
            Text('Năm $year', style: AppTheme.num(size: 13, weight: FontWeight.w700, color: c.text)),
          ]),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          onPressed: () {
            HapticFeedback.selectionClick();
            onChanged(year + 1);
          },
          icon: Icon(LucideIcons.chevronRight, size: 17, color: c.textSub),
        ),
      ]),
    );
  }
}

// ═════════════════════════ Banners, Empty & Error States ═════════════════════════

class XBanner extends StatelessWidget {
  final Tone tone;
  final String title;
  final String message;
  final Widget? action;

  const XBanner({
    super.key,
    required this.tone,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final fg = context.toneColor(tone);
    final bg = context.toneSoft(tone);
    final icon = switch (tone) {
      Tone.danger => LucideIcons.circleAlert,
      Tone.warn => LucideIcons.triangleAlert,
      Tone.success => LucideIcons.circleCheck,
      _ => LucideIcons.info,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: fg.withValues(alpha: 0.28), width: 0.9),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: fg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(message, style: TextStyle(fontSize: 12.5, color: context.c.textSub, height: 1.35)),
            ],
          ]),
        ),
        if (action != null) ...[
          const SizedBox(width: 8),
          action!,
        ],
      ]),
    );
  }
}

class XEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const XEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: c.primarySoft, shape: BoxShape.circle),
            child: Icon(icon, size: 25, color: c.primary),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: context.tt.titleSmall?.copyWith(color: c.text)),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(subtitle!, textAlign: TextAlign.center, style: context.tt.bodySmall?.copyWith(color: c.muted)),
          ],
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      ),
    );
  }
}

class XError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const XError({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return XEmpty(
      icon: LucideIcons.wifiOff,
      title: 'Không thể tải dữ liệu',
      subtitle: message,
      action: FilledButton.icon(
        onPressed: onRetry,
        icon: const Icon(LucideIcons.refreshCw, size: 16),
        label: const Text('Thử lại'),
      ),
    );
  }
}
