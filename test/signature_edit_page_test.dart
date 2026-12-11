import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:foc_app/views/overhaul/widgets/signature_edit_page.dart';

/// 统计画布像素中的深色像素数（笔迹为深色 0xFF172033，背景纯白）。
/// 栅格化是真实异步，必须放在 runAsync 里（FakeAsync 区内会永久挂起）。
Future<int> _countDarkPixels(
    WidgetTester t, RenderRepaintBoundary boundary) async {
  final dark = await t.runAsync<int>(() async {
    final image = await boundary.toImage();
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixels = byteData!.buffer.asUint8List();
    var dark = 0;
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      if (pixels[i] < 120 && pixels[i + 1] < 120) dark++;
    }
    return dark;
  });
  return dark ?? 0;
}

void main() {
  testWidgets('手写笔迹应绘制并渲染到画布像素上', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: SignatureEditPage(label: '测试签字')),
    );
    await t.pumpAndSettle();

    final gesture = await t.startGesture(const Offset(220, 350));
    await gesture.moveBy(const Offset(80, 40));
    await gesture.moveBy(const Offset(80, -20));
    await gesture.up();
    await t.pumpAndSettle();

    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(SignatureEditPage.canvasBoundaryKey),
    );
    final darkPixels = await _countDarkPixels(t, boundary);
    expect(darkPixels, greaterThan(10),
        reason: '签字笔迹应作为深色像素出现在画布上（回归：shouldRepaint 恒 false 导致画布从不重绘）');
  });

  testWidgets('清除后画布应恢复空白', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: SignatureEditPage(label: '测试签字')),
    );
    await t.pumpAndSettle();

    final gesture = await t.startGesture(const Offset(220, 350));
    await gesture.moveBy(const Offset(80, 40));
    await gesture.up();
    await t.pumpAndSettle();

    await t.tap(find.text('清除'));
    await t.pumpAndSettle();

    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(SignatureEditPage.canvasBoundaryKey),
    );
    final darkPixels = await _countDarkPixels(t, boundary);
    expect(darkPixels, 0, reason: '清除后不应残留深色笔迹像素');
  });

  testWidgets('确认签名应返回 PNG dataURL', (t) async {
    String? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await SignatureEditPage.push(context, label: '测试签字');
              },
              child: const Text('打开签字页'),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text('打开签字页'));
    await t.pumpAndSettle();

    final gesture = await t.startGesture(const Offset(220, 350));
    await gesture.moveBy(const Offset(80, 40));
    await gesture.up();
    await t.pumpAndSettle();

    // 确认流程内部有真实栅格化（export → toImage + PNG 编码），
    // 需在 runAsync 里等待完成；新版引擎 PNG 编码变慢，300ms 会不够
    await t.runAsync(() async {
      await t.tap(find.text('确认签名'));
      await Future<void>.delayed(const Duration(milliseconds: 2000));
    });
    await t.pumpAndSettle();
    // 先自行卸载页面，让路由 pop 引发的焦点变更微任务
    // 在 FocusManager 存活期间跑完；留到框架 teardown 才卸载
    // 会排在 FocusManager.dispose 之后（used after disposed）
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(milliseconds: 100));

    expect(result, isNotNull);
    expect(result!.startsWith('data:image/png;base64,'), isTrue);
  });
}
