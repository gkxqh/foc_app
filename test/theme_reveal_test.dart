import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/fy/fy_theme_reveal.dart';

/// 主题切换圆圈扩散：切换必须真实生效，覆盖层必须自摘（否则会盖死整屏）。
void main() {
  Widget host({
    required ValueChanged<ThemeMode> onPick,
    bool disableAnimations = false,
  }) {
    final controller = ValueNotifier<ThemeMode>(ThemeMode.light);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: controller,
      builder: (context, mode, _) => MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: mode,
          builder: (context, child) => RepaintBoundary(
            key: appRepaintBoundaryKey,
            child: Material(child: child!),
          ),
          home: Builder(
            // 与真实调用一致：取 Navigator 之内（有 Overlay 祖先）的 context
            builder: (innerContext) => Center(
              child: ElevatedButton(
                onPressed: () => fyRevealTheme(
                  innerContext,
                  const Offset(30, 30),
                  () async => controller.value = ThemeMode.dark,
                ),
                child: const Text('pick'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('扩散动画：主题真实切换且覆盖层自摘', (tester) async {
    await tester.pumpWidget(host(onPick: (_) {}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('pick'));
    // 截图超时兜底（200ms，测试引擎里 toImage 不回帧）触发 change；
    // 主题本身有 200ms 渐变动画，覆盖层 460ms 揭晓，settle 到终态再断言
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    // widget 测试环境没有 kIsWeb=true 分支，扩散路径照常覆盖
    expect(
      Theme.of(tester.element(find.text('pick'))).brightness,
      Brightness.dark,
    );
    expect(find.byType(RawImage), findsNothing);
  });

  testWidgets('减少动画：直接切换，不插入覆盖层', (tester) async {
    await tester.pumpWidget(host(onPick: (_) {}, disableAnimations: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('pick'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('pick'))).brightness,
      Brightness.dark,
    );
    expect(find.byType(RawImage), findsNothing);
  });
}
