import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/layout/window_class.dart';
import '../core/theme/app_theme.dart';
import 'common/app_snackbar.dart';
import '../providers/auth_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/overhaul_provider.dart';
import 'activity/activity_page.dart';
import 'home/claim_plaza_page.dart';
import 'home/home_page.dart';
import 'overhaul/overhaul_home_page.dart' show OverhaulHomePage, enterOverhaulTechWorkbench;
import 'overhaul/tech/tech_workbench_page.dart';
import 'overhaul/duty/workbench_page.dart';
import 'profile/profile_page.dart';
import 'toolbox/toolbox_page.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  /// 跨组件 Tab 切换注册:供大修入口卡等「按 id 跳 Tab」使用。
  /// 返回 false 表示目标 Tab 当前不可见(调用方自行降级为独立页面)。
  static bool Function(String tabId)? _tabSwitcher;

  static bool trySwitchToTab(String tabId) {
    final switcher = _tabSwitcher;
    if (switcher == null) return false;
    return switcher(tabId);
  }

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;

  // Tab 切换淡入：IndexedStack 保活页面，切换时对整个内容区做一次轻淡入
  late final AnimationController _fadeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  late final Animation<double> _fade = Tween(
    begin: 0.35,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    MainScaffold._tabSwitcher = _switchToTab;
  }

  @override
  void dispose() {
    MainScaffold._tabSwitcher = null;
    _fadeController.dispose();
    super.dispose();
  }

  /// 按 Tab id 切换;目标 Tab 隐藏时返回 false(调用方降级)
  bool _switchToTab(String tabId) {
    final auth = context.read<AuthProvider>();
    final visible = context
        .read<NavigationProvider>()
        .getVisibleItems(auth.isTechnician);
    final idx = visible.indexWhere((item) => item.id == tabId);
    if (idx == -1) return false;
    if (idx == _currentIndex) return true;
    _selectTab(idx);
    return true;
  }

  void _selectTab(int idx) {
    if (idx == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = idx);
    _fadeController.forward(from: 0);
    final visible = context
        .read<NavigationProvider>()
        .getVisibleItems(context.read<AuthProvider>().isTechnician);
    if (visible[idx].id == 'overhaul') {
      unawaited(_autoEnterOverhaul());
    }
  }

  /// 冷启动后首次进入大修 Tab:按记忆身份自动进入对应工作台;
  /// 返回身份选择页后本次会话不再自动进入(会话级标记,登录态不丢)。
  Future<void> _autoEnterOverhaul() async {
    final overhaul = context.read<OverhaulProvider>();
    // 等待启动恢复完成(含静默重登/自动绑定/活动探测),避免误判会话失效
    if (!overhaul.restored) await overhaul.restoreSession();
    if (!mounted) return;
    switch (overhaul.prepareAutoEnter()) {
      case OverhaulAutoEnter.tech:
        _pushOverhaulPage(const TechWorkbenchPage());
      case OverhaulAutoEnter.duty:
        _pushOverhaulPage(const DutyWorkbenchPage());
      case OverhaulAutoEnter.dutyExpired:
        showAppSnackBar(
          context,
          '值班登录已失效，请重新选择身份或登录值班码',
          type: SnackBarType.warning,
        );
      case OverhaulAutoEnter.needTechBind:
        // 主 App 未登录:弹登录页,登录完成后自动继续绑定并进入工作台
        await enterOverhaulTechWorkbench(context);
      case OverhaulAutoEnter.none:
        break;
    }
  }

  void _pushOverhaulPage(Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  Widget _buildPage(String id) {
    switch (id) {
      case 'home':
        return const HomePage();
      case 'plaza':
        return const ClaimPlazaPage();
      case 'overhaul':
        return const OverhaulHomePage();
      case 'toolbox':
        return const ToolboxPage();
      case 'activity':
        return const ActivityPage();
      case 'profile':
        return const ProfilePage();
      default:
        return const HomePage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = useSideNavigation(context);
    final auth = context.watch<AuthProvider>();
    final nav = context.watch<NavigationProvider>();
    final visibleItems = nav.getVisibleItems(auth.isTechnician);

    // 若当前索引超出可见列表范围（如某页面被隐藏或身份切换），自动矫正
    if (_currentIndex >= visibleItems.length) {
      _currentIndex = visibleItems.isEmpty ? 0 : visibleItems.length - 1;
    }

    final pages = visibleItems.map((item) => _buildPage(item.id)).toList();

    return Scaffold(
      body: Row(
        children: [
          if (wide)
            SafeArea(
              top: true,
              bottom: false,
              child: NavigationRail(
                selectedIndex: _currentIndex,
                onDestinationSelected: _selectTab,
                labelType: NavigationRailLabelType.all,
                indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.15),
                destinations: visibleItems
                    .map(
                      (item) => NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(
                          item.selectedIcon,
                          color: AppTheme.primaryBlue,
                        ),
                        label: Text(item.label),
                      ),
                    )
                    .toList(),
              ),
            ),
          if (wide) const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            child: FadeTransition(
              opacity: _fade,
              child: IndexedStack(
                index: _currentIndex,
                children: pages,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _selectTab,
              indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.15),
              destinations: visibleItems
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(
                        item.selectedIcon,
                        color: AppTheme.primaryBlue,
                      ),
                      label: item.label,
                    ),
                  )
                  .toList(),
            ),
    );
  }
}
