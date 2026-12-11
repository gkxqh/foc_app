import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/layout/window_class.dart';
import '../fy/fy.dart';
import 'me_page.dart';
import 'services_page.dart';
import 'workbench_page.dart';

/// 应用骨架：三个固定目的地。
///
/// 手机（<600dp）用底部标签栏；宽屏用左侧栏，形式对齐 account 账号中心。
/// 三个页面放在 [IndexedStack] 里保活，切换不丢状态。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _destinations = <({FyTabItem tab, Widget page})>[
    (tab: FyTabItem(en: 'WORKBENCH', zh: '工作台'), page: WorkbenchPage()),
    (tab: FyTabItem(en: 'SERVICES', zh: '服务'), page: ServicesPage()),
    (tab: FyTabItem(en: 'ME', zh: '我的'), page: MePage()),
  ];

  late int _index = widget.initialIndex.clamp(0, _destinations.length - 1);

  /// 已经建过的页面。其余的等第一次切到再建：入场动效在用户看得到的时候才播，
  /// 启动也不白建两页。建过的页面一直留着，切换不丢状态。
  late final Set<int> _built = {_index};

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _built.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = useSideNavigation(context);
    final tabs = [for (final d in _destinations) d.tab];
    final content = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < _destinations.length; i++)
          _built.contains(i) ? _destinations[i].page : const SizedBox.shrink(),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: FySystemUi.of(context),
      child: Scaffold(
        body: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FyRail(
                    items: tabs,
                    current: _index,
                    onTap: _select,
                    header: const FyBrand(en: 'FEIYANG', zh: '云上飞扬', size: 22),
                  ),
                  Expanded(child: content),
                ],
              )
            : content,
        bottomNavigationBar: wide
            ? null
            : FyTabBar(items: tabs, current: _index, onTap: _select),
      ),
    );
  }
}
