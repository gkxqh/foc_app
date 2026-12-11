import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fy_button.dart';
import 'fy_colors.dart';
import 'fy_primitives.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

/// 顶栏：不填色、不居中。英文眉标 + 粗体中文标题，下面一道细线。
///
/// 不是 `PreferredSizeWidget`：页面把它放在 `SafeArea(bottom: false)` 下的
/// `Column` 顶部，状态栏留白由页面处理。
class FyTopBar extends StatelessWidget {
  const FyTopBar({
    super.key,
    required this.en,
    required this.title,
    this.leading,
    this.actions = const [],
    this.size = 20,
    this.hairline = true,
  });

  final String en;
  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final double size;
  final bool hairline;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Fy.pagePad),
        decoration: BoxDecoration(
          border: hairline ? Border(bottom: BorderSide(color: c.rule)) : null,
        ),
        child: ConstrainedBox(
          // 高度只是下限：窄屏配大字号时眉标会折行，顶栏跟着变高而不是溢出
          constraints: const BoxConstraints(minHeight: Fy.topBarHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(child: FyPair(en, title, size: size)),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 标签栏 / 侧栏的一个目的地。
class FyTabItem {
  const FyTabItem({required this.en, required this.zh});

  /// 英文短标（WORKBENCH）
  final String en;

  /// 中文名（工作台）
  final String zh;
}

/// 底部标签栏：面板色 + 上缘细线，当前项是整格强调色，带切角和一小段深色记号。
/// 切换时强调色块移到新位置。始终有文字，不做纯图标标签。
class FyTabBar extends StatelessWidget {
  const FyTabBar({
    super.key,
    required this.items,
    required this.current,
    required this.onTap,
  });

  final List<FyTabItem> items;
  final int current;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: FySystemUi.of(context),
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + bottom),
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(top: BorderSide(color: c.rule)),
          ),
          child: SizedBox(
            height: 52,
            child: FySlidingSelector(
              count: items.length,
              current: current,
              inset: 3,
              tabLine: true,
              onSelect: (i) {
                if (i == current) return;
                HapticFeedback.selectionClick();
                onTap(i);
              },
              itemBuilder: (context, i) {
                final on = i == current;
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      items[i].en.toUpperCase(),
                      style: FyType.disp(
                        9,
                        weight: 600,
                        spacing: .14,
                        color: on ? c.onAccent : c.dim,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      items[i].zh,
                      style: FyType.disp(
                        14,
                        weight: on ? 700 : 500,
                        color: on ? c.onAccent : c.ink,
                        height: 1.2,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 宽屏侧栏：与 account 账号中心的左栏同一写法。当前项左缘一道强调边、
/// 次级面板底，英文小标转强调色。
class FyRail extends StatelessWidget {
  const FyRail({
    super.key,
    required this.items,
    required this.current,
    required this.onTap,
    this.header,
  });

  final List<FyTabItem> items;
  final int current;
  final ValueChanged<int> onTap;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: Fy.sideNavWidth,
        decoration: BoxDecoration(
          color: c.panel,
          border: Border(right: BorderSide(color: c.rule)),
        ),
        child: SafeArea(
          right: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 12),
            // 矮窗口配大字号时整栏可滚动，不出溢出条
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (header != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 12, 20),
                      child: header!,
                    ),
                  for (var i = 0; i < items.length; i++)
                    _railItem(context, i, c),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _railItem(BuildContext context, int i, FyColors c) {
    final on = i == current;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(i),
      child: Semantics(
        button: true,
        selected: on,
        child: AnimatedContainer(
          duration: Fy.d(context, Fy.wipe),
          curve: Fy.mech,
          height: 52,
          padding: const EdgeInsets.only(left: 15, right: 12),
          decoration: BoxDecoration(
            color: on ? c.panel2 : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: on ? c.accent : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                items[i].en.toUpperCase(),
                style: FyType.disp(
                  11,
                  weight: 600,
                  spacing: .16,
                  color: on ? c.accentInk : c.dim,
                  height: 1.2,
                ),
              ),
              Text(
                items[i].zh,
                style: FyType.text(
                  14,
                  weight: on ? 500 : 400,
                  color: on ? c.ink : c.ink2,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 主题切换按钮：右上角的等宽小字（与 account 登录页同款）。
class FyThemeToggle extends StatelessWidget {
  const FyThemeToggle({
    super.key,
    required this.dark,
    required this.onTap,
    this.labeled = true,
  });

  final bool dark;
  final VoidCallback onTap;

  /// 窄屏只留图标，不带 DARK / LIGHT 小字。
  final bool labeled;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyIconButton(
      icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
      label: dark ? '切换浅色主题' : '切换深色主题',
      size: 14,
      onTap: onTap,
      trailing: labeled
          ? FyMono(dark ? 'DARK' : 'LIGHT', spacing: 2, color: c.dim)
          : null,
    );
  }
}
