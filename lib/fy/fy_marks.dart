import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'fy_colors.dart';
import 'fy_tokens.dart';

/// 切角边框：四个角可各自指定 45° 切角边长，0 表示直角。
class FyCutBorder extends OutlinedBorder {
  const FyCutBorder({
    this.topLeft = 0,
    this.topRight = 0,
    this.bottomRight = 0,
    this.bottomLeft = 0,
    super.side = BorderSide.none,
  });

  /// 可点击形状：右上 + 左下各切 [cut]。
  const FyCutBorder.click({double cut = Fy.cut, super.side = BorderSide.none})
    : topLeft = 0,
      topRight = cut,
      bottomRight = 0,
      bottomLeft = cut;

  final double topLeft;
  final double topRight;
  final double bottomRight;
  final double bottomLeft;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  ShapeBorder scale(double t) => FyCutBorder(
    topLeft: topLeft * t,
    topRight: topRight * t,
    bottomRight: bottomRight * t,
    bottomLeft: bottomLeft * t,
    side: side.scale(t),
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width / 2));

  Path _path(Rect rect) {
    if (rect.isEmpty) return Path();
    // 切角不超过短边的一半，避免极端窄高比下多边形自交
    final limit = math.min(rect.width, rect.height) / 2;
    final tl = math.min(topLeft, limit);
    final tr = math.min(topRight, limit);
    final br = math.min(bottomRight, limit);
    final bl = math.min(bottomLeft, limit);
    return Path()
      ..moveTo(rect.left + tl, rect.top)
      ..lineTo(rect.right - tr, rect.top)
      ..lineTo(rect.right, rect.top + tr)
      ..lineTo(rect.right, rect.bottom - br)
      ..lineTo(rect.right - br, rect.bottom)
      ..lineTo(rect.left + bl, rect.bottom)
      ..lineTo(rect.left, rect.bottom - bl)
      ..lineTo(rect.left, rect.top + tl)
      ..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  FyCutBorder copyWith({BorderSide? side}) => FyCutBorder(
    topLeft: topLeft,
    topRight: topRight,
    bottomRight: bottomRight,
    bottomLeft: bottomLeft,
    side: side ?? this.side,
  );

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is FyCutBorder ? FyCutBorder.lerp(this, b, t) : super.lerpTo(b, t);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is FyCutBorder ? FyCutBorder.lerp(a, this, t) : super.lerpFrom(a, t);

  static FyCutBorder lerp(FyCutBorder a, FyCutBorder b, double t) =>
      FyCutBorder(
        topLeft: lerpDouble(a.topLeft, b.topLeft, t)!,
        topRight: lerpDouble(a.topRight, b.topRight, t)!,
        bottomRight: lerpDouble(a.bottomRight, b.bottomRight, t)!,
        bottomLeft: lerpDouble(a.bottomLeft, b.bottomLeft, t)!,
        side: BorderSide.lerp(a.side, b.side, t),
      );
}

/// 构造切角边框的简写。
FyCutBorder fyCut({
  double topLeft = 0,
  double topRight = 0,
  double bottomRight = 0,
  double bottomLeft = 0,
  BorderSide side = BorderSide.none,
}) => FyCutBorder(
  topLeft: topLeft,
  topRight: topRight,
  bottomRight: bottomRight,
  bottomLeft: bottomLeft,
  side: side,
);

/// 页面底纹：铺在整屏最底层的方格网格（`body` 的 40px 网格）。
class FyGround extends StatelessWidget {
  const FyGround({super.key, this.child, this.step = Fy.gridStep});

  final Widget? child;
  final double step;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GridPainter(FyColors.of(context).gridLine, step),
    child: child,
  );
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color, this.step);

  final Color color;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = Fy.hairline;
    // 半像素对齐，1px 线落在物理像素上不发虚
    final half = Fy.hairline / 2;
    for (var x = half; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = half; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.color != color || old.step != step;
}

/// 45° 斜线纹。用于空状态、处理中的按钮、骨架屏。
class FyHatch extends StatelessWidget {
  const FyHatch({
    super.key,
    this.child,
    this.color,
    this.alpha = 0.22,
    this.step = 9.2,
  });

  final Widget? child;
  final Color? color;
  final double alpha;
  final double step;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _HatchPainter(
      (color ?? FyColors.of(context).ink).withValues(alpha: alpha),
      step,
    ),
    child: child,
  );
}

class _HatchPainter extends CustomPainter {
  _HatchPainter(this.color, this.step);

  final Color color;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter old) =>
      old.color != color || old.step != step;
}

/// 遮住矩形的某一部分，只露出左侧 [t] 比例（或上方 [t] 比例）。
class FyFractionClipper extends CustomClipper<Rect> {
  const FyFractionClipper(this.t, {this.axis = Axis.horizontal});

  final double t;
  final Axis axis;

  @override
  Rect getClip(Size size) => axis == Axis.horizontal
      ? Rect.fromLTWH(0, 0, size.width * t, size.height)
      : Rect.fromLTWH(0, 0, size.width, size.height * t);

  @override
  bool shouldReclip(FyFractionClipper old) => old.t != t || old.axis != axis;
}
