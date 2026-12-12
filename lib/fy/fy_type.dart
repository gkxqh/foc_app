import 'package:flutter/material.dart';

/// 字体样式。
///
/// 宽体拉丁（Chakra Petch）配粗中文，中文落到系统黑体；数字、编号、日期用
/// 等宽（IBM Plex Mono）；正文用系统黑体常规字重。
abstract final class FyType {
  /// `--disp`
  static const String dispFont = 'Chakra Petch';

  /// `--mono`
  static const String monoFont = 'IBM Plex Mono';

  static const List<String> _cjk = [
    // web 端：index.html 声明了 Noto Sans SC 的 @font-face（Google Fonts 分片），
    // CanvasKit 从浏览器文档字体解析，中文粗体因此真实可用；原生无此字体名，落到系统黑体
    'Noto Sans SC',
    'PingFang SC',
    'Microsoft YaHei',
    'Noto Sans CJK SC',
    'sans-serif',
  ];

  /// 宽体拉丁：标签、按钮、眉标、字标。[spacing] 单位是 em。
  static TextStyle disp(
    double size, {
    double weight = 600,
    double spacing = 0,
    Color? color,
    double? height,
  }) => TextStyle(
    fontFamily: dispFont,
    fontFamilyFallback: _cjk,
    fontSize: size,
    fontWeight: _weight(weight),
    letterSpacing: spacing * size,
    color: color,
    height: height,
  );

  /// 等宽：数字、编号、日期、标签。[spacing] 单位是逻辑像素。
  static TextStyle mono(
    double size, {
    double weight = 500,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: monoFont,
    // 标签、校区名里有中文：拉丁与数字走等宽，中文落到系统黑体
    fontFamilyFallback: _cjk,
    fontSize: size,
    fontWeight: _weight(weight),
    letterSpacing: spacing,
    color: color,
  );

  /// 正文：系统黑体。
  static TextStyle text(
    double size, {
    double weight = 400,
    Color? color,
    double? height = 1.5,
  }) => TextStyle(
    fontFamilyFallback: _cjk,
    fontSize: size,
    fontWeight: _weight(weight),
    color: color,
    height: height,
  );

  /// 字标（`.brand-en`）：34 号、宽拉丁、拉开字距。
  static TextStyle brand(Color color, {double size = 34}) =>
      disp(size, weight: 700, spacing: .1, color: color, height: 1.0);

  /// 眉标（`.ef-eyebrow`）：12 号、全大写、.18em 字距。
  static TextStyle eyebrow(Color color, {double size = 12}) =>
      disp(size, weight: 600, spacing: .18, color: color);

  /// 按钮与行标题（`.ef-btn`）：14 号、600、.08em。
  static TextStyle label(Color color, {double size = 14}) =>
      disp(size, weight: 600, spacing: .08, color: color);

  /// 大数字（`.ef-stat .num`）：30 号等宽，数字等宽占位。
  static TextStyle stat(Color color, {double size = 30}) => mono(
    size,
    weight: 600,
    color: color,
  ).copyWith(height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]);

  /// 等宽标签（`.ef-tag`）。
  static TextStyle tag(Color color, {double size = 11, double weight = 500}) =>
      mono(size, weight: weight, color: color);

  static FontWeight _weight(double w) =>
      FontWeight.values[(w / 100).round().clamp(1, 9) - 1];
}
