import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../attendance/attendance_screen.dart';
import '../chat/chat_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../finance/finance_leave_screen.dart';
import '../menu/menu_screen.dart';

enum ShellTab { dashboard, attendance, finance, chat, menu }

final shellTabProvider = StateProvider<ShellTab>((ref) => ShellTab.dashboard);

/// Unread chat badge count (safely returns 0 on error).
final unreadChatCountProvider = FutureProvider.autoDispose<int>((ref) async {
  try {
    final res = await ref.read(apiClientProvider).get('/chat/unread-count');
    if (res is Map) {
      return Fmt.toInt(res['unread_count'] ?? res['count']);
    }
    return 0;
  } catch (_) {
    return 0;
  }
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

class _AppShellState extends ConsumerState<AppShell> with SingleTickerProviderStateMixin {
  final Set<ShellTab> _mounted = {ShellTab.dashboard};
  late final AnimationController _tabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1.0,
  );
  late final Animation<double> _fade = Tween<double>(begin: 0.92, end: 1.0).animate(
    CurvedAnimation(parent: _tabAnim, curve: Curves.easeOutCubic),
  );

  static final List<_TabDef> _tabs = [
    _TabDef(ShellTab.dashboard, 'Tổng quan', LucideIcons.layoutDashboard, () => const DashboardScreen()),
    _TabDef(ShellTab.attendance, 'Chấm công', LucideIcons.clock, () => const AttendanceScreen()),
    _TabDef(ShellTab.finance, 'Thu nhập', LucideIcons.wallet, () => const FinanceLeaveScreen()),
    _TabDef(ShellTab.chat, 'Tin nhắn', LucideIcons.messageCircle, () => const ChatScreen()),
    _TabDef(ShellTab.menu, 'Thêm', LucideIcons.layoutGrid, () => const MenuScreen()),
  ];

  @override
  void dispose() {
    _tabAnim.dispose();
    super.dispose();
  }

  void _selectTab(ShellTab id) {
    if (ref.read(shellTabProvider) == id) return;
    HapticFeedback.selectionClick();
    ref.read(shellTabProvider.notifier).state = id;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ShellTab>(shellTabProvider, (prev, next) {
      if (prev != next && !MediaQuery.disableAnimationsOf(context)) {
        _tabAnim.forward(from: 0);
      }
    });

    final navStyle = ref.watch(appearanceProvider.select((s) => s.navStyle));
    final current = ref.watch(shellTabProvider);
    _mounted.add(current);
    final index = _tabs.indexWhere((t) => t.id == current);
    final unread = ref.watch(unreadChatCountProvider).valueOrNull ?? 0;
    final isTablet = Sp.isTablet(context);
    final floating = navStyle == AppNavStyle.floating;

    final content = FadeTransition(
      opacity: _fade,
      child: IndexedStack(
        index: index < 0 ? 0 : index,
        children: [
          for (final t in _tabs)
            KeyedSubtree(
              key: ValueKey(t.id),
              child: _mounted.contains(t.id) ? t.build() : const SizedBox.shrink(),
            ),
        ],
      ),
    );

    return PopScope(
      canPop: current == ShellTab.dashboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(ShellTab.dashboard);
      },
      child: isTablet
          ? Scaffold(
              body: Row(children: [
                _AdaptiveNavRail(
                  tabs: _tabs,
                  selectedIndex: index < 0 ? 0 : index,
                  unreadChat: unread,
                  onSelect: (i) => _selectTab(_tabs[i].id),
                ),
                Expanded(child: content),
              ]),
            )
          : Scaffold(
              extendBody: floating,
              body: content,
              bottomNavigationBar: floating
                  ? _FloatingPillBottomBar(
                      tabs: _tabs,
                      selectedIndex: index < 0 ? 0 : index,
                      unreadChat: unread,
                      onSelect: (i) => _selectTab(_tabs[i].id),
                    )
                  : _DockedPillBottomBar(
                      tabs: _tabs,
                      selectedIndex: index < 0 ? 0 : index,
                      unreadChat: unread,
                      onSelect: (i) => _selectTab(_tabs[i].id),
                    ),
            ),
    );
  }
}

class _AdaptiveNavRail extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final int unreadChat;
  final ValueChanged<int> onSelect;

  const _AdaptiveNavRail({
    required this.tabs,
    required this.selectedIndex,
    required this.unreadChat,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: 88,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.border, width: 0.8)),
        boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 14, offset: const Offset(2, 0))],
      ),
      child: SafeArea(
        right: false,
        child: Column(children: [
          const SizedBox(height: 14),
          const BrandBadge(size: 44),
          const SizedBox(height: 6),
          Text('Hiệp Lợi', style: AppTheme.num(size: 10.5, weight: FontWeight.w800, color: c.textSub)),
          const SizedBox(height: 18),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (_, i) {
                final t = tabs[i];
                final active = i == selectedIndex;
                final badge = t.id == ShellTab.chat ? unreadChat : 0;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    decoration: BoxDecoration(
                      color: active ? c.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      _NavIconBadge(icon: t.icon, active: active, badge: badge),
                      const SizedBox(height: 5),
                      Text(
                        t.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? c.primary : c.muted,
                        ),
                      ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _FloatingPillBottomBar extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final int unreadChat;
  final ValueChanged<int> onSelect;

  const _FloatingPillBottomBar({
    required this.tabs,
    required this.selectedIndex,
    required this.unreadChat,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = context.isDark;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottomInset > 8 ? bottomInset + 6 : 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.42 : 0.11),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: dark ? 0.88 : 0.94),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: dark ? Colors.white.withValues(alpha: 0.08) : c.border.withValues(alpha: 0.85),
                  width: 0.9,
                ),
              ),
              child: Row(children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _PillNavItem(
                      tab: tabs[i],
                      active: i == selectedIndex,
                      badge: tabs[i].id == ShellTab.chat ? unreadChat : 0,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockedPillBottomBar extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final int unreadChat;
  final ValueChanged<int> onSelect;

  const _DockedPillBottomBar({
    required this.tabs,
    required this.selectedIndex,
    required this.unreadChat,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.30 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(6, 6, 6, bottomInset > 6 ? bottomInset : 8),
      child: Row(children: [
        for (var i = 0; i < tabs.length; i++)
          Expanded(
            child: _PillNavItem(
              tab: tabs[i],
              active: i == selectedIndex,
              badge: tabs[i].id == ShellTab.chat ? unreadChat : 0,
              onTap: () => onSelect(i),
            ),
          ),
      ]),
    );
  }
}

class _PillNavItem extends StatelessWidget {
  final _TabDef tab;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _PillNavItem({
    required this.tab,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = active ? c.primary : c.muted;

    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 210),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(horizontal: active ? 16 : 9, vertical: 5),
                decoration: BoxDecoration(
                  color: active ? c.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: _NavIconBadge(icon: tab.icon, active: active, badge: badge),
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.8,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavIconBadge extends StatelessWidget {
  final IconData icon;
  final bool active;
  final int badge;

  const _NavIconBadge({required this.icon, required this.active, required this.badge});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = active ? c.primary : c.muted;
    return Stack(clipBehavior: Clip.none, children: [
      AnimatedScale(
        scale: active ? 1.06 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: Icon(icon, size: 20.5, color: fg),
      ),
      if (badge > 0)
        Positioned(
          top: -5,
          right: -9,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
            constraints: const BoxConstraints(minWidth: 16),
            decoration: BoxDecoration(
              color: c.danger,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: c.surface, width: 1.4),
            ),
            child: Text(
              badge > 99 ? '99+' : '$badge',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.15),
            ),
          ),
        ),
    ]);
  }
}
