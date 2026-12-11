import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/core/network/api_client.dart';
import 'package:foc_app/fy/fy.dart';
import 'package:foc_app/models/user_model.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/views/common/flip_card.dart';
import 'package:foc_app/views/home/tech_id_card_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 技术员证金色图（视觉回归 / 展示用）。普通 `flutter test` 直接跳过；
/// 更新或生成图片：
///   FY_GOLDEN=1 flutter test --update-goldens test/golden_tech_card_test.dart
///
/// 测试环境没有系统字体：显式加载 Chakra Petch / IBM Plex Mono（pubspec 资产）
/// 和 Microsoft YaHei（Windows 系统字体，中文兜底），保证截图文字可读。
void main() {
  if (Platform.environment['FY_GOLDEN'] != '1') return;
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    Future<ByteData> asset(String path) => rootBundle.load(path);
    Future<ByteData> file(String path) async =>
        ByteData.view((await File(path).readAsBytes()).buffer);

    final chakra = FontLoader('Chakra Petch')
      ..addFont(asset('assets/fonts/chakra-petch-400.ttf'))
      ..addFont(asset('assets/fonts/chakra-petch-600.ttf'))
      ..addFont(asset('assets/fonts/chakra-petch-700.ttf'));
    await chakra.load();
    final plex = FontLoader('IBM Plex Mono')
      ..addFont(asset('assets/fonts/ibm-plex-mono-400.ttf'))
      ..addFont(asset('assets/fonts/ibm-plex-mono-500.ttf'))
      ..addFont(asset('assets/fonts/ibm-plex-mono-600.ttf'));
    await plex.load();
    final yahei = FontLoader('Microsoft YaHei')
      ..addFont(file('C:/Windows/Fonts/msyh.ttc'))
      ..addFont(file('C:/Windows/Fonts/msyhbd.ttc'));
    await yahei.load();
    // 测试环境所有未指定字体的文字都用引擎的 FlutterTest 字体（方块）；
    // 用真实字体顶掉它，截图才可读。不影响真实运行（真机走系统字体）。
    final testFont = FontLoader('FlutterTest')
      ..addFont(file('C:/Windows/Fonts/msyh.ttc'))
      ..addFont(file('C:/Windows/Fonts/msyhbd.ttc'));
    await testFont.load();
  });

  final user = UserModel(
    uid: 'T2024',
    nickname: '小飞',
    campus: '江安',
    role: 'technician',
  );

  testWidgets('技术员证整页：正面（卡 + 持证档案）→ 背面（二维码 + 履历）', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await ApiClient().init();
    await ApiClient().clearToken();
    // 返回一条已完成工单：履历区展示真实数据形态
    ApiClient().debugUseAdapter(
      _FakeAdapter(
        (options, _) => _json({
          'success': true,
          'data': [
            {
              'id': 'T-2024-0007',
              'create_time': '2024-10-01 14:20:00',
              'repair_status': 'Done',
              'device_type': '笔记本',
              'fault_type': '设备清灰',
            },
          ],
        }, 200),
      ),
    );

    tester.view.physicalSize = const Size(420, 1180);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final auth = AuthProvider()..setUserForTest(user);
    await tester.pumpWidget(
      RepaintBoundary(
        child: ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: FyTheme.light(),
            darkTheme: FyTheme.dark(),
            home: const TechIdCardPage(),
          ),
        ),
      ),
    );
    // 卡面有齿轮缓转、电路呼吸等循环动画，不能 pumpAndSettle（永不落定）；
    // 固定推进把入场动效（最慢约 650ms）播完即可
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 700));

    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/tech_card_front.png'),
    );

    await tester.tap(find.byType(FlipCard));
    await tester.pump(const Duration(milliseconds: 600));

    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/tech_card_back.png'),
    );
  });
}

ResponseBody _json(Object body, int status) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions options, int attempt)
  respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options, 1);

  @override
  void close({bool force = false}) {}
}
