import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_header_backdrop.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';
import 'appearance_screen.dart';
import 'audit_screen.dart';
import 'employees_screen.dart';
import 'overtime_screen.dart';
import 'security_screens.dart';
import 'union_screen.dart';

class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  void _showProfileSheet(BuildContext context, AuthUser user, String serverUrl) {
    showXSheet(
      context,
      title: user.displayName,
      subtitle: '@${user.username} · ${Fmt.roleVn(user.role)}',
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
        child: XCard(
          padding: EdgeInsets.zero,
          child: InfoList([
            InfoRow('Họ và tên', user.displayName),
            InfoRow('Tên đăng nhập', '@${user.username}', copyable: true),
            InfoRow('Vai trò', Fmt.roleVn(user.role), valueColor: ctx.c.primary),
            if (user.employeeId != null) InfoRow('Mã hồ sơ NV', '#${user.employeeId}', numeric: true),
            InfoRow('Máy chủ đang kết nối', serverUrl, copyable: true),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final user = ref.watch(authProvider).user;
    final app = ref.watch(appearanceProvider);
    final serverUrl = ref.watch(serverUrlProvider);
    final isHttps = serverUrl.toLowerCase().startsWith('https://');
    final displayHost = serverUrl.replaceFirst(RegExp(r'^https?://'), '');

    return Scaffold(
      appBar: AppBar(title: const Text('Tiện ích & Cài đặt')),
      body: XConstrainedBody(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 124),
          children: [
            // Hero Profile Banner (XNK Style)
            PressScale(
              onTap: user == null ? null : () => _showProfileSheet(context, user, serverUrl),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(color: c.primary.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 6)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: AppHeaderBackdrop(
                    borderRadius: BorderRadius.zero,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.20),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.50), width: 1.5),
                          ),
                          child: Text(
                            user?.initials ?? 'HL',
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user?.displayName ?? 'Người dùng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '@${user?.username ?? ''}',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.80), fontSize: 12.5),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(Sp.rPill),
                                ),
                                child: Text(
                                  Fmt.roleVn(user?.role),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(LucideIcons.chevronRight, size: 18, color: Colors.white.withValues(alpha: 0.85)),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 2-Column Bento Module Cards (Manager / Admin)
            if (user != null && user.isManager) ...[
              XSection(
                title: 'Phân hệ theo dõi',
                subtitle: 'Truy cập nhanh nhân sự, tăng ca và quỹ công đoàn',
                boxed: false,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _BentoModuleCard(
                            icon: LucideIcons.users,
                            tone: Tone.primary,
                            title: 'Nhân sự',
                            subtitle: 'Hồ sơ & bộ phận',
                            onTap: () => pushPage(context, const EmployeesScreen()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _BentoModuleCard(
                            icon: LucideIcons.zap,
                            tone: Tone.warn,
                            title: 'Tăng ca (OT)',
                            subtitle: 'Thường, CN & Lễ',
                            onTap: () => pushPage(context, const OvertimeScreen()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _BentoModuleCard(
                            icon: LucideIcons.landmark,
                            tone: Tone.success,
                            title: 'Quỹ Công đoàn',
                            subtitle: 'Ngân hàng & tiền mặt',
                            onTap: () => pushPage(context, const UnionScreen()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: user.isAdmin
                              ? _BentoModuleCard(
                                  icon: LucideIcons.shieldCheck,
                                  tone: Tone.accent,
                                  title: 'Nhật ký Audit',
                                  subtitle: 'Giám sát bảo mật',
                                  onTap: () => pushPage(context, const AuditScreen()),
                                )
                              : _BentoModuleCard(
                                  icon: LucideIcons.palette,
                                  tone: Tone.accent,
                                  title: 'Giao diện',
                                  subtitle: 'Màu sắc & phông chữ',
                                  onTap: () => pushPage(context, const AppearanceScreen()),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // Appearance & Personalization
            XSection(
              title: 'Giao diện & Cá nhân hóa',
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: XSegmented<ThemeMode>(
                      options: const [
                        (ThemeMode.light, 'Sáng'),
                        (ThemeMode.dark, 'Tối'),
                        (ThemeMode.system, 'Hệ thống'),
                      ],
                      selected: app.themeMode,
                      onChanged: (m) => ref.read(appearanceProvider.notifier).setThemeMode(m),
                    ),
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: c.border),
                  XListRow(
                    icon: LucideIcons.palette,
                    iconColor: c.primary,
                    title: 'Studio Giao diện & Màu sắc',
                    subtitle: '${app.fontStyle.label} · ${app.navStyle == AppNavStyle.floating ? 'Navbar Nổi' : 'Navbar Cố định'}',
                    trailing: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: app.primaryColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.borderStrong, width: 1.5),
                      ),
                    ),
                    showChevron: true,
                    onTap: () => pushPage(context, const AppearanceScreen()),
                  ),
                ],
              ),
            ),

            // Security & Account
            XSection(
              title: 'Bảo mật & Tài khoản',
              child: InfoList([
                XListRow(
                  icon: LucideIcons.smartphone,
                  iconColor: c.primary,
                  title: 'Thiết bị & Phiên đăng nhập',
                  subtitle: 'Xem và thu hồi phiên từ xa',
                  showChevron: true,
                  onTap: () => pushPage(context, const SessionsScreen()),
                ),
                XListRow(
                  icon: LucideIcons.keyRound,
                  iconColor: c.warn,
                  title: 'Đổi mật khẩu',
                  subtitle: 'Cập nhật mật khẩu & bảo vệ tài khoản',
                  showChevron: true,
                  onTap: () => pushPage(context, const ChangePasswordScreen()),
                ),
                XListRow(
                  icon: LucideIcons.server,
                  iconColor: isHttps ? c.success : c.warn,
                  title: 'Địa chỉ máy chủ (VPS / LAN)',
                  subtitle: displayHost,
                  trailing: StatusChip(
                    isHttps ? 'HTTPS' : 'HTTP',
                    tone: isHttps ? Tone.success : Tone.warn,
                    dense: true,
                  ),
                  showChevron: true,
                  onTap: () => showServerSettingsDialog(context, ref),
                ),
              ]),
            ),

            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'Đăng xuất tài khoản?',
                  message: 'Phiên đăng nhập hiện tại trên thiết bị này sẽ được đóng an toàn.',
                  confirmLabel: 'Đăng xuất',
                  danger: true,
                );
                if (ok) {
                  await ref.read(authProvider.notifier).logout();
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: c.danger,
                side: BorderSide(color: c.danger.withValues(alpha: 0.45)),
              ),
              icon: const Icon(LucideIcons.logOut, size: 17),
              label: const Text('Đăng xuất'),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Hiệp Lợi HR Android v2.0 · Modern Fintech Harbor UI',
                style: TextStyle(fontSize: 11.5, color: c.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BentoModuleCard extends StatelessWidget {
  final IconData icon;
  final Tone tone;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _BentoModuleCard({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = context.toneColor(tone);
    final bg = context.toneSoft(tone);

    return PressScale(
      onTap: onTap,
      child: XCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, size: 20, color: fg),
                ),
                const Spacer(),
                Icon(LucideIcons.arrowUpRight, size: 16, color: c.muted),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.text),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ],
        ),
      ),
    );
  }
}
