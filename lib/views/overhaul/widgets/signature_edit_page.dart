import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../common/app_snackbar.dart';

/// 全屏手写签字页（银行 App 式交互）：
/// 签字独占整页画布，不与外层滚动容器抢手势；笔画重绘收敛在画布子树内保证流畅。
/// 点「确认签名」以白底 PNG dataURL 返回；取消/返回返回 null（调用方保留原签字）。
class SignatureEditPage extends StatefulWidget {
  const SignatureEditPage({super.key, required this.label});

  final String label;

  /// 画布导出边界（测试亦通过此 key 做像素校验）
  @visibleForTesting
  static final GlobalKey canvasBoundaryKey = GlobalKey(debugLabel: 'signatureCanvasBoundary');

  /// 打开签字页并等待签字结果。
  static Future<String?> push(BuildContext context, {required String label}) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SignatureEditPage(label: label),
      ),
    );
  }

  @override
  State<SignatureEditPage> createState() => _SignatureEditPageState();
}

class _SignatureEditPageState extends State<SignatureEditPage> {
  final _canvasKey = GlobalKey<_SignatureCanvasState>();
  bool _confirming = false;

  Future<void> _confirm() async {
    if (_confirming) return;
    final canvas = _canvasKey.currentState;
    if (canvas == null || !canvas.hasInk) return;
    setState(() => _confirming = true);
    final dataUrl = await canvas.export();
    if (!mounted) return;
    if (dataUrl == null) {
      setState(() => _confirming = false);
      showAppSnackBar(context, '签字生成失败，请重试', type: SnackBarType.error);
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(dataUrl);
  }

  @override
  Widget build(BuildContext context) {
    final subColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final hasInk = _canvasKey.currentState?.hasInk ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.label),
        actions: [
          TextButton(
            onPressed: () => _canvasKey.currentState?.clear(),
            child: const Text('清除'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              0,
            ),
            child: Text(
              '请在下方白色区域内手写签名，写完点击「确认签名」',
              style: AppText.captionSm.copyWith(color: subColor),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: _SignatureCanvas(
                key: _canvasKey,
                onInkChanged: (_) => setState(() {}),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: ElevatedButton(
                onPressed: hasInk && !_confirming ? _confirm : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(_confirming ? '生成签名中...' : '确认签名'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 签字画布：笔画数据与重绘都收敛在本子树内，避免整页随笔画重建。
class _SignatureCanvas extends StatefulWidget {
  const _SignatureCanvas({super.key, this.onInkChanged});

  /// 笔迹出现/清空时回调，用于外部刷新「确认签名」按钮可用态。
  final void Function(bool hasInk)? onInkChanged;

  @override
  State<_SignatureCanvas> createState() => _SignatureCanvasState();
}

class _SignatureCanvasState extends State<_SignatureCanvas> {
  final List<List<Offset>> _strokes = [];
  bool _hasInk = false;

  bool get hasInk => _hasInk;

  void clear() {
    if (_strokes.isEmpty && !_hasInk) return;
    _strokes.clear();
    _hasInk = false;
    widget.onInkChanged?.call(false);
    setState(() {});
  }

  Offset _clampToLocal(Offset raw) {
    final box = context.findRenderObject() as RenderBox?;
    final size = box?.size ?? Size.zero;
    return Offset(
      raw.dx.clamp(0, size.width).toDouble(),
      raw.dy.clamp(0, size.height).toDouble(),
    );
  }

  void _onPanStart(DragStartDetails details) {
    setState(() {
      _strokes.add([_clampToLocal(details.localPosition)]);
      if (!_hasInk) {
        _hasInk = true;
        widget.onInkChanged?.call(true);
      }
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.last.add(_clampToLocal(details.localPosition)));
  }

  /// 导出白底签字 PNG dataURL（画布实际像素 × 设备像素比）
  Future<String?> export() async {
    if (!_hasInk) return null;
    try {
      final boundary = SignatureEditPage.canvasBoundaryKey.currentContext
          ?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null || boundary.size.isEmpty) return null;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final image = await boundary.toImage(pixelRatio: dpr);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      return 'data:image/png;base64,${base64Encode(byteData.buffer.asUint8List())}';
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outlineVariant;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: outline),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: _onPanStart,
        onPanUpdate: _onPanUpdate,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                key: SignatureEditPage.canvasBoundaryKey,
                child: CustomPaint(
                  painter: _SignatureCanvasPainter(strokes: _strokes),
                  size: Size.infinite,
                  isComplex: true,
                  willChange: true,
                ),
              ),
              if (!_hasInk)
                const IgnorePointer(
                  child: Center(
                    child: Text(
                      '请在此区域内手写签名',
                      style: TextStyle(fontSize: 14, color: Color(0xFFB0B8C4)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignatureCanvasPainter extends CustomPainter {
  _SignatureCanvasPainter({required this.strokes});

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFFFFF),
    );

    final paint = Paint()
      ..color = const Color(0xFF172033)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        // 单点点击也留一个点痕
        canvas.drawCircle(stroke.first, 1.2, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      canvas.drawPath(_smoothPath(stroke), paint);
    }
  }

  /// 中点二次贝塞尔平滑，笔迹更连贯
  static Path _smoothPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final mid = Offset(
        (points[i].dx + points[i + 1].dx) / 2,
        (points[i].dy + points[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    return path;
  }

  @override
  bool shouldRepaint(covariant _SignatureCanvasPainter oldDelegate) =>
      // painter 与旧 delegate 共享同一可变 strokes 列表引用，
      // 按内容比较永远相等导致画布从不重绘（笔迹不可见的根因）；
      // 本子树仅在笔画变化时 setState，无条件重绘即可。
      true;
}
