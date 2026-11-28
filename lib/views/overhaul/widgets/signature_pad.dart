import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

/// 手写签字板：技术员/机主签字共用。
/// 交互对齐大修网页端 canvas 签字：触摸绘制、清除重签、
/// 导出为 PNG dataURL（服务端直接落库并随详情返回）。
/// 支持初始签字回填（维修草稿恢复场景）。
class SignaturePad extends StatefulWidget {
  const SignaturePad({
    super.key,
    required this.label,
    this.initialDataUrl,
    this.onChanged,
  });

  final String label;
  final String? initialDataUrl;
  final void Function(String? dataUrl)? onChanged;

  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  final List<List<Offset>> _strokes = [];
  final GlobalKey _canvasKey = GlobalKey();
  bool _hasInk = false;
  String? _lastExported;
  String? _restoredDataUrl;

  bool get hasSignature => _hasInk || (_restoredDataUrl?.isNotEmpty ?? false);

  /// 当前生效的签字 dataURL（恢复的或新画的）
  String? get signatureDataUrl =>
      _lastExported ?? _restoredDataUrl ?? widget.initialDataUrl;

  @override
  void initState() {
    super.initState();
    final initial =
        widget.initialDataUrl?.isNotEmpty == true ? widget.initialDataUrl : null;
    if (initial != null) {
      _restoredDataUrl = initial;
      _hasInk = true;
    }
  }

  void clear() {
    _strokes.clear();
    _hasInk = false;
    _restoredDataUrl = null;
    _lastExported = null;
    widget.onChanged?.call(null);
    setState(() {});
  }

  void _onPanStart(DragStartDetails details) {
    final local = _toLocalPoint(details.localPosition);
    _strokes.add([local]);
    _hasInk = true;
    setState(() {});
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_strokes.isEmpty) return;
    _strokes.last.add(_toLocalPoint(details.localPosition));
    setState(() {});
  }

  void _onPanEnd(DragEndDetails details) {
    _export();
  }

  Offset _toLocalPoint(Offset raw) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    final size = box?.size ?? Size.zero;
    return Offset(
      raw.dx.clamp(0, size.width),
      raw.dy.clamp(0, size.height),
    );
  }

  /// 渲染白底签字图并导出 PNG dataURL（离屏绘制，画布尺寸取 widget 实际像素）
  Future<void> _export() async {
    if (!_hasInk) return;
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    final size = box?.size;
    if (size == null || size.isEmpty) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final pixelW = (size.width * dpr).round();
    final pixelH = (size.height * dpr).round();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(dpr);
    canvas.drawColor(const Color(0xFFFFFFFF), BlendMode.srcOver);

    final paint = Paint()
      ..color = const Color(0xFF172033)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      if (stroke.isEmpty) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(pixelW, pixelH);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;
    final dataUrl =
        'data:image/png;base64,${base64Encode(byteData.buffer.asUint8List())}';
    if (dataUrl == _lastExported) return;
    _lastExported = dataUrl;
    if (!mounted) return;
    HapticFeedback.selectionClick();
    widget.onChanged?.call(dataUrl);
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outlineVariant;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: outline),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.label, style: AppText.titleSm),
              ),
              TextButton(
                onPressed: clear,
                child: Text('清除'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          GestureDetector(
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            child: Container(
              key: _canvasKey,
              height: 160,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.thumb),
              ),
              child: Stack(
                children: [
                  // 草稿恢复的既有签字（画布底层，可继续在其上补签）
                  if (_restoredDataUrl != null && _strokes.isEmpty)
                    Positioned.fill(
                      child: SignaturePreview(
                        dataUrl: _restoredDataUrl!,
                        height: 160,
                      ),
                    ),
                  CustomPaint(
                    painter: _SignaturePainter(strokes: _strokes),
                    size: Size.infinite,
                  ),
                ],
              ),
            ),
          ),
          if (!_hasInk)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                '请在上方白色区域内手写签名',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter({required this.strokes});

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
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
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) =>
      oldDelegate.strokes.length != strokes.length ||
      (strokes.isNotEmpty &&
          oldDelegate.strokes.isNotEmpty &&
          oldDelegate.strokes.last.length != strokes.last.length);
}

/// 签字图预览（详情页查看历史签字）
class SignaturePreview extends StatelessWidget {
  const SignaturePreview({super.key, required this.dataUrl, this.height = 72});

  final String dataUrl;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (!dataUrl.startsWith('data:image')) return const SizedBox.shrink();
    final base64Part = dataUrl.split(',').last;
    Uint8List? bytes;
    try {
      bytes = base64Decode(base64Part);
    } catch (_) {
      return const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: Image.memory(
        bytes,
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
      ),
    );
  }
}
