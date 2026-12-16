import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';
import 'audit_screen.dart';
import 'employees_screen.dart';
import 'overtime_screen.dart';
import 'security_screens.dart';
import 'union_screen.dart';

class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final user = ref.watch(authProvider).user;
    final themeMode = ref.watch(themeModeProvider);
    final serverUrl = ref.watch(serverUrlProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Tiện ích & Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        children: [
          // Profile banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: c.heroGradient,
              ),
              borderRadius: BorderRadius.circular(Sp.rCard),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  child: Text(
                    (user?.displayName ?? 'H').substring(0, 1).toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? 'Người dùng',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '@${user?.username ?? ''} · ${Fmt.roleVn(user?.role)}',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (user != null && user.isManager) ...[
            const SizedBox(height: 18),
            const HLSectionTitle('Phân hệ theo dõi'),
            const SizedBox(height: 8),
            HLCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _MenuTile(
                    icon: LucideIcons.users,
                    title: 'Danh sách nhân sự',
                    subtitle: 'Tra cứu hồ sơ, bộ phận, ca làm mặc định',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmployeesScreen())),
                  ),
                  Divider(height: 1, color: c.border),
                  _MenuTile(
                    icon: LucideIcons.clock,
                    title: 'Theo dõi tăng ca (OT)',
                    subtitle: 'Tổng hợp giờ tăng ca thường, Chủ nhật, Lễ',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OvertimeScreen())),
                  ),
                  Divider(height: 1, color: c.border),
                  _MenuTile(
                    icon: LucideIcons.landmark,
                    title: 'Quỹ Công đoàn',
                    subtitle: 'Số dư quỹ ngân hàng, tiền mặt & giao dịch',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnionScreen())),
                  ),
                  if (user.isAdmin) ...[
                    Divider(height: 1, color: c.border),
                    _MenuTile(
                      icon: LucideIcons.shield,
                      title: 'Nhật ký bảo mật & Audit',
                      subtitle: 'Giám sát lịch sử đăng nhập & thay đổi dữ liệu',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditScreen())),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          const HLSectionTitle('Bảo mật & Tài khoản'),
          const SizedBox(height: 8),
          HLCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _MenuTile(
                  icon: LucideIcons.smartphone,
                  title: 'Thiết bị & Phiên đăng nhập',
                  subtitle: 'Xem và thu hồi phiên đăng nhập từ xa',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SessionsScreen())),
                ),
                Divider(height: 1, color: c.border),
                _MenuTile(
                  icon: LucideIcons.keyRound,
                  title: 'Đổi mật khẩu',
                  subtitle: 'Cập nhật mật khẩu và bảo vệ tài khoản',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
                ),
                Divider(height: 1, color: c.border),
                _MenuTile(
                  icon: LucideIcons.server,
                  title: 'Địa chỉ máy chủ (LAN / VPS)',
                  subtitle: serverUrl,
                  onTap: () => showServerSettingsDialog(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const HLSectionTitle('Giao diện hiển thị'),
          const SizedBox(height: 8),
          HLCard(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                _ThemeOption(
                  label: 'Sáng',
                  icon: LucideIcons.sun,
                  selected: themeMode == ThemeMode.light,
                  onTap: () => ref.read(themeModeProvider.notifier).setMode(ThemeMode.light),
                ),
                const SizedBox(width: 8),
                _ThemeOption(
                  label: 'Tối',
                  icon: LucideIcons.moon,
                  selected: themeMode == ThemeMode.dark,
                  onTap: () => ref.read(themeModeProvider.notifier).setMode(ThemeMode.dark),
                ),
                const SizedBox(width: 8),
                _ThemeOption(
                  label: 'Hệ thống',
                  icon: LucideIcons.monitor,
                  selected: themeMode == ThemeMode.system,
                  onTap: () => ref.read(themeModeProvider.notifier).setMode(ThemeMode.system),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Đăng xuất tài khoản?'),
                  content: const Text('Phiên đăng nhập hiện tại trên thiết bị này sẽ được đóng an toàn.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đăng xuất')),
                  ],
                ),
              );
              if (ok == true) {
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
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Hiệp Lợi HR Android v1.0.0 · Precision Ledger UI',
              style: TextStyle(fontSize: 11.5, color: c.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, size: 18, color: c.primary),
      ),
      title: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
      trailing: Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? c.primarySoft : c.subtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? c.primary : c.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: selected ? c.primary : c.muted),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.primary : c.textSub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
