import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../attendance/attendance_screen.dart';
import '../chat/chat_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../finance/finance_leave_screen.dart';
import '../menu/menu_screen.dart';

enum ShellTab { dashboard, attendance, finance, chat, menu }

final shellTabProvider = StateProvider<ShellTab>((ref) => ShellTab.dashboard);

final unreadChatCountProvider = FutureProvider<int>((ref) async {
  try {
    final res = await ref.read(apiClientProvider).get('/chat/unread-count');
    if (res is Map) return (res['unread_count'] as num?)?.toInt() ?? 0;
  } catch (_) {}
  return 0;
});

class _TabDef {
  final ShellTab id;
  final String label;
  final IconData icon;
  final Widget Function() build;
  const _TabDef(this.id, this.label, this.icon, this.build);
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final Set<ShellTab> _mounted = {ShellTab.dashboard};

  static final List<_TabDef> _tabs = [
    _TabDef(ShellTab.dashboard, 'Tổng quan', LucideIcons.layoutDashboard, () => const DashboardScreen()),
    _TabDef(ShellTab.attendance, 'Chấm công', LucideIcons.clock, () => const AttendanceScreen()),
    _TabDef(ShellTab.finance, 'Lương & Phép', LucideIcons.wallet, () => const FinanceLeaveScreen()),
    _TabDef(ShellTab.chat, 'Tin nhắn', LucideIcons.messageSquare, () => const ChatScreen()),
    _TabDef(ShellTab.menu, 'Thêm', LucideIcons.layoutGrid, () => const MenuScreen()),
  ];

  void _selectTab(ShellTab id) {
    if (ref.read(shellTabProvider) == id) return;
    HapticFeedback.selectionClick();
    ref.read(shellTabProvider.notifier).state = id;
    if (id == ShellTab.chat) {
      ref.invalidate(unreadChatCountProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(shellTabProvider);
    _mounted.add(current);
    final index = _tabs.indexWhere((t) => t.id == current).clamp(0, _tabs.length - 1);
    final unread = ref.watch(unreadChatCountProvider).valueOrNull ?? 0;
    final isTablet = Sp.isTablet(context);

    final body = IndexedStack(
      index: index,
      children: [
        for (final t in _tabs)
          KeyedSubtree(
            key: ValueKey(t.id),
            child: _mounted.contains(t.id) ? t.build() : const SizedBox.shrink(),
          ),
      ],
    );

    return PopScope(
      canPop: current == ShellTab.dashboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(ShellTab.dashboard);
      },
      child: isTablet
          ? Scaffold(
              body: Row(
                children: [
                  _TabletRail(tabs: _tabs, selectedIndex: index, unread: unread, onSelect: (i) => _selectTab(_tabs[i].id)),
                  Expanded(child: body),
                ],
              ),
            )
          : Scaffold(
              extendBody: true,
              body: body,
              bottomNavigationBar: _FloatingPillNavBar(
                tabs: _tabs,
                selectedIndex: index,
                unread: unread,
                onSelect: (i) => _selectTab(_tabs[i].id),
              ),
            ),
    );
  }
}

class _FloatingPillNavBar extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final int unread;
  final ValueChanged<int> onSelect;

  const _FloatingPillNavBar({
    required this.tabs,
    required this.selectedIndex,
    required this.unread,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = context.isDark;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset > 8 ? bottomInset + 6 : 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.44 : 0.12),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: dark ? 0.90 : 0.95),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: c.border, width: 0.9),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: _NavPill(
                        tab: tabs[i],
                        active: i == selectedIndex,
                        badge: tabs[i].id == ShellTab.chat ? unread : 0,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  final _TabDef tab;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _NavPill({
    required this.tab,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = active ? c.primary : c.muted;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.symmetric(horizontal: active ? 14 : 8, vertical: 5),
              decoration: BoxDecoration(
                color: active ? c.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(tab.icon, size: 20, color: fg),
                  if (badge > 0)
                    Positioned(
                      top: -5,
                      right: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(color: c.danger, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabletRail extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final int unread;
  final ValueChanged<int> onSelect;

  const _TabletRail({
    required this.tabs,
    required this.selectedIndex,
    required this.unread,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: 86,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 14),
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: c.heroGradient),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('HL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: tabs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _NavPill(
                  tab: tabs[i],
                  active: i == selectedIndex,
                  badge: tabs[i].id == ShellTab.chat ? unread : 0,
                  onTap: () => onSelect(i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
