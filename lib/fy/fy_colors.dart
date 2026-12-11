import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 随深浅主题变化的颜色。组件一律用 [FyColors.of] 取，不写死色值。
///
/// 字段注释里的 `--xxx` 是 account.feiyang.ac.cn `fy-ui.css` 的对应变量。
@immutable
class FyColors extends ThemeExtension<FyColors> {
  const FyColors({
    required this.paper,
    required this.gridLine,
    required this.panel,
    required this.panel2,
    required this.rule,
    required this.dim,
    required this.gray,
    required this.ink,
    required this.ink2,
    required this.inputBg,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.danger,
    required this.dangerFill,
    required this.ok,
    required this.info,
    required this.work,
    required this.warn,
    required this.mark,
    required this.scrim,
  });

  /// 页面底色（--bg）
  final Color paper;

  /// 底纹网格线（--grid-line）
  final Color gridLine;

  /// 面板、输入框、底栏（--panel）
  final Color panel;

  /// 次级面板：分段控件底、选中行底（--panel-2）
  final Color panel2;

  /// 1px 细线（--line）
  final Color rule;

  /// 说明文字、字段名（--dim）
  final Color dim;

  /// 标签文字（--gray）
  final Color gray;

  /// 主文字（--tx）
  final Color ink;

  /// 次级文字（--tx-2）
  final Color ink2;

  /// 输入框底色（--input-bg）
  final Color inputBg;

  /// 强调填充：此处、可点、醒目（--accent）
  final Color accent;

  /// 强调色上的文字（--on-accent）
  final Color onAccent;

  /// 强调色作文字（--accent-tx）
  final Color accentInk;

  /// 危险：删除、关闭（--red）
  final Color danger;

  /// 危险填充的浅底（--red-fill）
  final Color dangerFill;

  /// 成功（--ok）。强调色是红，不能用来表示成功。
  final Color ok;

  /// 以下三个是 App 侧补充的状态色，`fy-ui.css` 未定义。
  final Color info; // 待分配 / 待接单
  final Color work; // 进行中
  final Color warn; // 等待确认

  /// 结构标注黄（foc 介绍页 --yel #ffd800）：编号、标记、警戒纹这类
  /// 「结构」元素。只做装饰，不做操作色——操作色只有强调红。
  /// 浅色主题用加深琥珀，保证白底可读。
  final Color mark;

  /// 弹层遮罩
  final Color scrim;

  /// 深色
  static const FyColors dark = FyColors(
    paper: Color(0xFF0D0D0F),
    gridLine: Color(0x06F2F1EC),
    panel: Color(0xFF17181C),
    panel2: Color(0xFF1C1E23),
    rule: Color(0xFF2A2C33),
    dim: Color(0xFF7B7B84),
    gray: Color(0xFF9B9BA2),
    ink: Color(0xFFF2F1EC),
    ink2: Color(0xFFE9E6DC),
    inputBg: Color(0xFF17181C),
    accent: Color(0xFFFF5340),
    onAccent: Color(0xFF17181C),
    accentInk: Color(0xFFFF5340),
    danger: Color(0xFFFF5340),
    dangerFill: Color(0x00000000),
    ok: Color(0xFF3ECF8E),
    info: Color(0xFF7FB2EA),
    work: Color(0xFFF0A84A),
    warn: Color(0xFFE5C24A),
    mark: Color(0xFFFFD800),
    scrim: Color(0xB8000000),
  );

  /// 浅色
  static const FyColors light = FyColors(
    paper: Color(0xFFF4F4F2),
    gridLine: Color(0x0817181C),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFF0EFEB),
    rule: Color(0xFFD9D9D6),
    dim: Color(0xFF5C5C5C),
    gray: Color(0xFF6B6C72),
    ink: Color(0xFF17181C),
    ink2: Color(0xFF2A2C33),
    inputBg: Color(0xFFFFFFFF),
    accent: Color(0xFFFF5340),
    onAccent: Color(0xFF17181C),
    accentInk: Color(0xFFC0281A),
    danger: Color(0xFFD63C2A),
    dangerFill: Color(0xFFFDF0EE),
    ok: Color(0xFF146B41),
    info: Color(0xFF2F6FB0),
    work: Color(0xFF9A5A14),
    warn: Color(0xFF826500),
    mark: Color(0xFF8F7400),
    scrim: Color(0xB8000000),
  );

  static FyColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<FyColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  FyColors copyWith({
    Color? paper,
    Color? gridLine,
    Color? panel,
    Color? panel2,
    Color? rule,
    Color? dim,
    Color? gray,
    Color? ink,
    Color? ink2,
    Color? inputBg,
    Color? accent,
    Color? onAccent,
    Color? accentInk,
    Color? danger,
    Color? dangerFill,
    Color? ok,
    Color? info,
    Color? work,
    Color? warn,
    Color? mark,
    Color? scrim,
  }) => FyColors(
    paper: paper ?? this.paper,
    gridLine: gridLine ?? this.gridLine,
    panel: panel ?? this.panel,
    panel2: panel2 ?? this.panel2,
    rule: rule ?? this.rule,
    dim: dim ?? this.dim,
    gray: gray ?? this.gray,
    ink: ink ?? this.ink,
    ink2: ink2 ?? this.ink2,
    inputBg: inputBg ?? this.inputBg,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    accentInk: accentInk ?? this.accentInk,
    danger: danger ?? this.danger,
    dangerFill: dangerFill ?? this.dangerFill,
    ok: ok ?? this.ok,
    info: info ?? this.info,
    work: work ?? this.work,
    warn: warn ?? this.warn,
    mark: mark ?? this.mark,
    scrim: scrim ?? this.scrim,
  );

  @override
  FyColors lerp(FyColors? other, double t) {
    if (other == null) return this;
    return FyColors(
      paper: Color.lerp(paper, other.paper, t)!,
      gridLine: Color.lerp(gridLine, other.gridLine, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      panel2: Color.lerp(panel2, other.panel2, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      dim: Color.lerp(dim, other.dim, t)!,
      gray: Color.lerp(gray, other.gray, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      inputBg: Color.lerp(inputBg, other.inputBg, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentInk: Color.lerp(accentInk, other.accentInk, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerFill: Color.lerp(dangerFill, other.dangerFill, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      info: Color.lerp(info, other.info, t)!,
      work: Color.lerp(work, other.work, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      mark: Color.lerp(mark, other.mark, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
    );
  }
}

/// 标签、提示的语义色调。
enum FyTone { neutral, accent, ok, info, work, warn, danger }

/// 取语义色调对应的颜色。
Color fyToneColor(FyColors c, FyTone tone) => switch (tone) {
  FyTone.neutral => c.gray,
  FyTone.accent => c.accent,
  FyTone.ok => c.ok,
  FyTone.info => c.info,
  FyTone.work => c.work,
  FyTone.warn => c.warn,
  FyTone.danger => c.danger,
};

/// 系统栏样式：系统栏透明，图标明度随主题。
abstract final class FySystemUi {
  static const light = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  static const dark = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  static SystemUiOverlayStyle of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
