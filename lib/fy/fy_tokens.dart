import 'package:flutter/widgets.dart';

/// 设计系统常量（不随主题变化）。
///
/// 形状与尺寸取自 account.feiyang.ac.cn 的 `fy-ui.css`，动效曲线、时长与
/// 错开间隔取自 endfield-ui-skill 的动效规则。随主题变化的颜色见 `FyColors`。
abstract final class Fy {
  // ── 形状 ──
  /// 可点击形状的切角边长（`--cut`）：右上 + 左下各切一刀。
  static const double cut = 9;

  /// 大面积形状（头像、底部弹层）的切角。
  static const double cutLarge = 22;

  /// 页面底纹方格的间距（`body` 上的 40px 网格）。
  static const double gridStep = 40;

  // ── 尺寸 ──
  static const double hairline = 1;
  static const double touch = 44;
  static const double contentMax = 1180;
  static const double pagePad = 16;
  static const double sideNavWidth = 232;
  static const double topBarHeight = 64;
  static const double tabBarHeight = 68;

  // ── 动效曲线 ──
  /// 出现：迅速到位后稳住（`--motion`）。
  static const Cubic snap = Cubic(0.16, 1, 0.3, 1);

  /// 快门：慢起、硬停。擦入、推入、通电和所有退出都用它。
  static const Cubic mech = Cubic(0.7, 0, 0.2, 1);

  /// 普通过渡：颜色变化、三色条扫过。
  static const Cubic ease = Cubic(0.2, 0.7, 0.1, 1);

  // ── 时长 ──
  static const Duration press = Duration(milliseconds: 100);
  static const Duration wipe = Duration(milliseconds: 280);
  static const Duration row = Duration(milliseconds: 200);
  static const Duration come = Duration(milliseconds: 160);
  static const Duration comeStep = Duration(milliseconds: 60);
  static const Duration drive = Duration(milliseconds: 260);
  static const Duration power = Duration(milliseconds: 520);
  static const Duration comeRow = Duration(milliseconds: 320);
  /// 换页快门的进场时长。比返场长，让 mech 的慢起段展开。
  static const Duration shutterIn = Duration(milliseconds: 500);

  /// 换页快门的返场时长。返回是用户想尽快离开，保持利落。
  static const Duration shutter = Duration(milliseconds: 360);
  static const Duration fill = Duration(milliseconds: 450);
  static const Duration scrimIn = Duration(milliseconds: 200);
  static const Duration scrimOut = Duration(milliseconds: 160);
  static const Duration sheetIn = Duration(milliseconds: 360);
  static const Duration sheetOut = Duration(milliseconds: 240);
  static const Duration dialogIn = Duration(milliseconds: 280);
  static const Duration dialogOut = Duration(milliseconds: 180);
  static const Duration toastIn = Duration(milliseconds: 280);
  static const Duration toastHold = Duration(milliseconds: 2000);
  static const Duration toastOut = Duration(milliseconds: 160);
  static const Duration settle = Duration(milliseconds: 600);

  // ── 错开间隔（只用三档） ──
  static const Duration staggerRow = Duration(milliseconds: 38);
  static const Duration staggerSegment = Duration(milliseconds: 45);
  static const Duration staggerBlock = Duration(milliseconds: 40);

  /// 系统要求减少动态效果时动效时长归零，直接显示最终状态。
  static Duration d(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;

  /// 页面转场用的减少动效判断（路由对象拿不到 BuildContext）。
  static bool get reduceMotion => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .disableAnimations;
}
