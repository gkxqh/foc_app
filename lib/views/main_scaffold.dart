import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/layout/window_class.dart';
import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/navigation_provider.dart';
import 'activity/activity_page.dart';
import 'home/claim_plaza_page.dart';
import 'home/home_page.dart';
import 'profile/profile_page.dart';
import 'toolbox/toolbox_page.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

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
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void _selectTab(int idx) {
    if (idx == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = idx);
    _fadeController.forward(from: 0);
  }

  Widget _buildPage(String id) {
    switch (id) {
      case 'home':
        return const HomePage();
      case 'plaza':
        return const ClaimPlazaPage();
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
