import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/widgets/app_header_backdrop.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

/// Appearance & Personalization Studio mirroring IMEX N (XNK) Android.
/// All preferences persist locally via SharedPreferences with zero backend impact.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  Future<void> _openRgbPicker(
    BuildContext context, {
    required String title,
    required Color initial,
    required Color defaultColor,
    String? resetLabel,
    Future<void> Function()? onReset,
    required Future<void> Function(Color color, String hex) onApply,
  }) async {
    var r = (initial.r * 255).round().clamp(0, 255);
    var g = (initial.g * 255).round().clamp(0, 255);
    var b = (initial.b * 255).round().clamp(0, 255);

    await showXSheet(
      context,
      title: title,
      subtitle: 'Kéo thanh trượt R / G / B để chọn màu sắc tuỳ ý',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final c = ctx.c;
          final picked = Color.fromARGB(255, r, g, b);
          final hex = AppearanceState.formatHex(picked);
          final grad = AppearanceState.buildGradient3(picked);

          Widget sliderRow(String ch, int val, Color active, ValueChanged<int> onChanged) {
            return Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text(ch, style: AppTheme.num(size: 13, weight: FontWeight.w800, color: active)),
                ),
                Expanded(
                  child: Slider(
                    value: val.toDouble(),
                    min: 0,
                    max: 255,
                    activeColor: active,
                    inactiveColor: c.subtle,
                    onChanged: (v) => onChanged(v.round()),
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '$val',
                    textAlign: TextAlign.right,
                    style: AppTheme.num(size: 12.5, weight: FontWeight.w700, color: c.textSub),
                  ),
                ),
              ],
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: grad,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: picked.withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: Row(
                    children: [
                      const BrandBadge(size: 42, translucent: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Hiệp Lợi HR · Xem trước',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Nút bấm, thanh điều hướng & tiêu đề tự đồng bộ',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(Sp.rPill),
                        ),
                        child: Text(hex, style: AppTheme.num(size: 11.5, weight: FontWeight.w800, color: Colors.white)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                sliderRow('R', r, const Color(0xFFE53935), (v) => setModal(() => r = v)),
                sliderRow('G', g, const Color(0xFF00A86B), (v) => setModal(() => g = v)),
                sliderRow('B', b, const Color(0xFF1A6BFF), (v) => setModal(() => b = v)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          if (onReset != null) {
                            await onReset();
                            if (ctx.mounted) Navigator.pop(ctx);
                          } else {
                            setModal(() {
                              r = (defaultColor.r * 255).round();
                              g = (defaultColor.g * 255).round();
                              b = (defaultColor.b * 255).round();
                            });
                          }
                        },
                        child: Text(resetLabel ?? 'Mặc định'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: picked, foregroundColor: Colors.white),
                        onPressed: () async {
                          await onApply(picked, hex);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Áp dụng'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appearanceProvider);
    final user = ref.watch(authProvider).user;
    final c = context.c;
    final notifier = ref.read(appearanceProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Giao diện & Cá nhân hóa'),
        actions: [
          TextButton(
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Khôi phục giao diện mặc định?',
                message: 'Màu chủ đạo, nền Header, phông chữ và thanh điều hướng sẽ trở về cấu hình gốc.',
                confirmLabel: 'Khôi phục',
              );
              if (ok) {
                await notifier.resetDefaults();
                if (context.mounted) showSnack(context, 'Đã khôi phục giao diện mặc định');
              }
            },
            child: const Text('Đặt lại'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: XConstrainedBody(
        maxWidth: 760,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            // Live Hero Preview Card
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  children: [
                    AppHeaderBackdrop(
                      height: 112,
                      borderRadius: BorderRadius.zero,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.22),
                              border: Border.all(color: Colors.white54, width: 1.4),
                            ),
                            child: Text(
                              user?.initials ?? 'HL',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Xem trước trực tiếp',
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.84), fontSize: 11.5),
                                ),
                                Text(
                                  user?.displayName ?? 'Hiệp Lợi HR',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(Sp.rPill),
                            ),
                            child: Text(
                              app.primaryHex,
                              style: AppTheme.num(size: 11, weight: FontWeight.w700, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      color: c.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusChip(app.fontStyle.label, tone: Tone.primary, icon: LucideIcons.type, dense: true),
                              StatusChip(
                                app.navStyle == AppNavStyle.floating ? 'Navbar Nổi' : 'Navbar Cố định',
                                tone: Tone.success,
                                dense: true,
                              ),
                            ],
                          ),
                          Text(
                            app.compactCards ? 'Thẻ gọn' : 'Thẻ thoáng',
                            style: context.tt.labelSmall?.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 1. Light / Dark / System
            XSection(
              title: 'Chế độ sáng / tối',
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: XSegmented<ThemeMode>(
                  options: const [
                    (ThemeMode.light, 'Sáng'),
                    (ThemeMode.dark, 'Tối'),
                    (ThemeMode.system, 'Hệ thống'),
                  ],
                  selected: app.themeMode,
                  onChanged: notifier.setThemeMode,
                ),
              ),
            ),

            // 2. Primary Accent Color
            XSection(
              title: 'Màu chủ đạo',
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final p in AccentPreset.all)
                          GestureDetector(
                            onTap: () => notifier.setPrimaryColor(p.color),
                            child: Tooltip(
                              message: p.name,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: p.color,
                                  borderRadius: BorderRadius.circular(13),
                                  border: app.primaryColorValue == p.color.toARGB32()
                                      ? Border.all(color: c.text, width: 2.5)
                                      : null,
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.color.withValues(alpha: 0.25),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: app.primaryColorValue == p.color.toARGB32()
                                    ? const Icon(LucideIcons.check, color: Colors.white, size: 17)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _openRgbPicker(
                          context,
                          title: 'Màu chủ đạo ứng dụng',
                          initial: app.primaryColor,
                          defaultColor: AppearanceState.defaultPrimary,
                          onApply: (col, hex) async {
                            await notifier.setPrimaryColor(col);
                            if (context.mounted) showSnack(context, 'Đã đổi màu chủ đạo sang $hex');
                          },
                        ),
                        icon: Icon(LucideIcons.palette, size: 17, color: c.primary),
                        label: Text('Chọn màu RGB tuỳ ý (${app.primaryHex})'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Header Background
            XSection(
              title: 'Nền đầu trang (Trang chủ & Đăng nhập)',
              child: InfoList([
                XListRow(
                  icon: LucideIcons.sparkles,
                  iconColor: c.primary,
                  title: 'Đồng bộ màu chủ đạo',
                  subtitle: 'Gradient tự động chuyển sắc theo màu chủ đạo',
                  trailing: !app.useCustomHeaderColor ? Icon(LucideIcons.circleCheck, size: 20, color: c.primary) : null,
                  onTap: notifier.setHeaderSync,
                ),
                XListRow(
                  icon: LucideIcons.paintbrush,
                  iconColor: c.accent,
                  title: 'Màu gradient riêng',
                  subtitle: app.useCustomHeaderColor
                      ? 'Đang dùng màu ${app.headerHex}'
                      : 'Chọn dải màu RGB riêng cho phần đầu trang',
                  trailing: app.useCustomHeaderColor
                      ? Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: app.headerColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 2),
                          ),
                        )
                      : null,
                  showChevron: true,
                  onTap: () => _openRgbPicker(
                    context,
                    title: 'Màu nền Header Trang chủ',
                    initial: app.useCustomHeaderColor ? app.headerColor : app.primaryColor,
                    defaultColor: app.primaryColor,
                    resetLabel: 'Đồng bộ màu chủ đạo',
                    onReset: () async {
                      await notifier.setHeaderSync();
                      if (context.mounted) showSnack(context, 'Đã đồng bộ nền Header với màu chủ đạo');
                    },
                    onApply: (col, hex) async {
                      await notifier.setHeaderColor(col);
                      if (context.mounted) showSnack(context, 'Đã cập nhật màu nền Header ($hex)');
                    },
                  ),
                ),
              ]),
            ),

            // 4. Navbar Style
            XSection(
              title: 'Thanh điều hướng (Navbar)',
              child: InfoList([
                for (final st in AppNavStyle.values)
                  XListRow(
                    icon: st == AppNavStyle.floating ? LucideIcons.panelBottom : LucideIcons.dock,
                    iconColor: app.navStyle == st ? c.primary : c.muted,
                    title: st.label,
                    subtitle: st.subtitle,
                    trailing: app.navStyle == st ? Icon(LucideIcons.circleCheck, size: 20, color: c.primary) : null,
                    onTap: () => notifier.setNavStyle(st),
                  ),
              ]),
            ),

            // 5. Typography & Layout Density
            XSection(
              title: 'Phông chữ & Bố cục',
              child: InfoList([
                for (final f in AppFontStyle.values)
                  XListRow(
                    icon: LucideIcons.type,
                    iconColor: app.fontStyle == f ? c.primary : c.muted,
                    title: f.label,
                    subtitle: f.subtitle,
                    trailing: app.fontStyle == f ? Icon(LucideIcons.circleCheck, size: 20, color: c.primary) : null,
                    onTap: () => notifier.setFontStyle(f),
                  ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
                  title: Text('Chế độ thẻ gọn', style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    'Thu nhỏ khoảng đệm thẻ để hiển thị nhiều dòng hơn',
                    style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12),
                  ),
                  value: app.compactCards,
                  onChanged: notifier.setCompactCards,
                ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
                  title: Text('Ẩn số tiền nhạy cảm', style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    'Che lương, tiền ăn, quỹ thành •••••• khi mở ở nơi đông người',
                    style: context.tt.bodySmall?.copyWith(color: c.muted, fontSize: 12),
                  ),
                  value: app.hideAmounts,
                  onChanged: (_) => notifier.toggleHideAmounts(),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
