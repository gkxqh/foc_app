import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../providers/config_provider.dart';
import '../views/common/floating_mascot.dart';
import 'mascot_assets.dart';
import 'mascot_config.dart';

/// 吉祥物显示尺寸档。sm 用于空态/气泡，lg 用于迎宾与完成页。
enum MascotSize { sm, lg }

/// 飞扬娘角色组件。
///
/// 在 [FloatingMascot] 的入场 + 浮动动效之上，补两件事：
/// 1. 亮/暗主题自动切换带浅色描边的资产，避免黑外套糊在深色底上；
/// 2. 姿态/表情/立绘切换时走 AnimatedSwitcher crossfade，不硬切。
///
/// 无障碍：「减弱动态」时 [FloatingMascot] 与 crossfade 都会静止；
/// 读屏只念 [semanticLabel]（默认「飞扬娘」），不念台词。
class MascotWidget extends StatelessWidget {
  const MascotWidget.pose(
    this.pose, {
    super.key,
    this.slot,
    this.size = MascotSize.sm,
    this.height,
    this.semanticLabel,
    this.onTap,
    this.forceDark = false,
    this.fallbackIcon = Icons.smart_toy_rounded,
  }) : expr = null,
       figure = null;

  const MascotWidget.expr(
    this.expr, {
    super.key,
    this.slot,
    this.size = MascotSize.sm,
    this.height,
    this.semanticLabel,
    this.onTap,
    this.forceDark = false,
    this.fallbackIcon = Icons.face_rounded,
  }) : pose = null,
       figure = null;

  const MascotWidget.figure(
    this.figure, {
    super.key,
    this.slot,
    this.size = MascotSize.lg,
    this.height,
    this.semanticLabel,
    this.onTap,
    this.forceDark = false,
    this.fallbackIcon = Icons.badge_rounded,
  }) : pose = null,
       expr = null;

  /// 所属展示位：设置页可单独控制；null 表示只受总开关控制。
  final MascotSlot? slot;
  final MascotPose? pose;
  final MascotExpr? expr;
  final MascotFigure? figure;
  final MascotSize size;
  final double? height;
  final String? semanticLabel;
  final VoidCallback? onTap;

  /// 卡面等固定深色容器：即使 App 是浅色主题也用描边变体。
  final bool forceDark;

  final IconData fallbackIcon;

  double get _defaultHeight => switch (size) {
    MascotSize.sm => 110,
    MascotSize.lg => 200,
  };

  String _asset(BuildContext context) {
    final dark = forceDark || Theme.of(context).brightness == Brightness.dark;
    final p = pose;
    final e = expr;
    final f = figure;
    if (p != null) return MascotAssets.pose(p, dark: dark);
    if (e != null) return MascotAssets.expr(e, dark: dark);
    if (f != null) return MascotAssets.figure(f, dark: dark);
    return MascotAssets.pose(MascotPose.stand, dark: dark);
  }

  @override
  Widget build(BuildContext context) {
    // 全局开关：关闭时整个组件不占位。用 try/catch 兼容单测里
    // 没有 ConfigProvider 祖先的场景（默认按开启处理）。
    bool visible = true;
    try {
      final config = context.watch<ConfigProvider>();
      visible = slot == null ? config.showMascot : config.mascotVisible(slot!);
    } on ProviderNotFoundException {
      // 无 Provider 时保持默认显示
    }
    if (!visible) return const SizedBox.shrink();

    final asset = _asset(context);
    final Widget mascot = AnimatedSwitcher(
      duration: Fy.d(context, const Duration(milliseconds: 200)),
      switchInCurve: Fy.snap,
      switchOutCurve: Fy.snap,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: FloatingMascot(
        // key 决定切换：同一 asset 不重建，跨 asset 才淡入淡出
        key: ValueKey<String>(asset),
        asset: asset,
        fallbackIcon: fallbackIcon,
        height: height ?? _defaultHeight,
      ),
    );
    final Widget body = Semantics(
      label: semanticLabel ?? '飞扬娘',
      button: onTap != null,
      child: mascot,
    );
    if (onTap == null) return body;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: body,
    );
  }
}
