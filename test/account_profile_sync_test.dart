import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/fy/fy_theme.dart';
import 'package:foc_app/models/user_model.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/providers/theme_provider.dart';
import 'package:foc_app/providers/update_provider.dart';
import 'package:foc_app/services/account_center_service.dart';
import 'package:foc_app/shell/me_page.dart';
import 'package:foc_app/views/account/account_page.dart';
import 'package:foc_app/views/profile/settings_page.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions options) respond;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return await respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('UserModel 解析 is_admin 与 technician 共存', () {
    final u = UserModel.fromJson({
      'uid': '100',
      'id': '100',
      'role': 'technician',
      'is_admin': true,
      'nickname': '会长兼技术员',
    });
    expect(u.isAdmin, isTrue);
    expect(u.isTechnician, isTrue);
    expect(u.toJson()['is_admin'], isTrue);
  });

  testWidgets('MePage 菜单：技术员见接单意愿设置与联系客服，普通用户不见个人设置/接单意愿设置', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final theme = ThemeProvider();
    final update = UpdateProvider();

    // 技术员（兼管理员）
    final techAuth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(
        UserModel(
          uid: '1',
          id: '1',
          role: 'technician',
          isAdminFlag: true,
          nickname: '顾同学',
        ),
      );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: techAuth),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ChangeNotifierProvider<UpdateProvider>.value(value: update),
        ],
        child: MaterialApp(theme: FyTheme.light(), home: const Scaffold(body: MePage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('管理员'), findsOneWidget);
    expect(find.text('技术员'), findsOneWidget);
    expect(find.text('账号与安全'), findsOneWidget);
    expect(find.text('接单意愿设置'), findsOneWidget);
    expect(find.text('联系客服'), findsOneWidget);
    expect(find.text('个人设置'), findsNothing);

    // 普通用户
    final userAuth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(
        UserModel(uid: '2', id: '2', role: 'user', nickname: '普通同学'),
      );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: userAuth),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ChangeNotifierProvider<UpdateProvider>.value(value: update),
        ],
        child: MaterialApp(theme: FyTheme.light(), home: const Scaffold(body: MePage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('普通用户'), findsOneWidget);
    expect(find.text('账号与安全'), findsOneWidget);
    expect(find.text('联系客服'), findsOneWidget);
    expect(find.text('个人设置'), findsNothing);
    expect(find.text('接单意愿设置'), findsNothing);
  });

  testWidgets('SettingsPage 精简为纯接单意愿设置，非技术员显示空态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final techAuth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(
        UserModel(uid: '1', id: '1', role: 'technician', wants: 'c', maxConcurrent: 2),
      );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: techAuth,
        child: MaterialApp(theme: FyTheme.light(), home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('接单意愿设置'), findsOneWidget);
    expect(find.text('接单意向'), findsOneWidget);
    expect(find.text('同时接单上限'), findsOneWidget);
    expect(find.text('多校区接单意愿'), findsOneWidget);
    expect(find.text('用户昵称'), findsNothing);
    expect(find.text('所在校区'), findsNothing);
    expect(find.text('联系客服'), findsNothing);

    final userAuth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(UserModel(uid: '2', id: '2', role: 'user'));
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: userAuth,
        child: MaterialApp(theme: FyTheme.light(), home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('接单意愿设置仅对技术员开放'), findsOneWidget);
  });

  testWidgets('AccountPage 邮箱改绑：拦截同邮箱，验证新邮箱后重载并展示新邮箱', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var currentEmail = 'old@feiyang.ac.cn';
    final adapter = _FakeAdapter((options) async {
      final route = options.uri.queryParameters['route'];
      if (route == 'account/summary') {
        return _json({
          'success': true,
          'identity': {
            'id': 2104,
            'nickname': '测试同学',
            'campus': '江安',
            'phone_masked': '138****0001',
            'email': currentEmail,
            'student_no': '2024000000001',
            'avatar_url': null,
            'role': 'technician',
            'is_admin': true,
            'is_technician': true,
            'department': '维修部',
            'member_since': '2024-09-01',
          },
          'passkey_count': 1,
        });
      }
      if (route == 'email/send') {
        return _json({'success': true, 'status': 'code_sent'});
      }
      if (route == 'email/bind') {
        final data = options.data as Map;
        currentEmail = data['email'].toString();
        return _json({'success': true, 'status': 'bound', 'sub': '2104'});
      }
      return _json({'success': false, 'message': 'unexpected route $route'}, 404);
    });
    AccountCenterService.instance.debugAttachAdapter(adapter);

    final auth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(UserModel(uid: '1', id: '1', role: 'technician', isAdminFlag: true));
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(theme: FyTheme.light(), home: const AccountPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('管理员'), findsOneWidget);
    expect(find.text('技术员'), findsOneWidget);
    expect(find.text('更换邮箱'), findsOneWidget);

    await tester.tap(find.text('更换邮箱'));
    await tester.pumpAndSettle();

    // 输入同邮箱应被拦截
    await tester.enterText(find.byType(TextField).first, 'OLD@feiyang.ac.cn');
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送验证码'));
    await tester.pumpAndSettle();
    expect(find.text('新邮箱不能与当前邮箱相同'), findsOneWidget);
    expect(
      adapter.requests.any((r) => r.uri.queryParameters['route'] == 'email/send'),
      isFalse,
    );
    await tester.pump(const Duration(seconds: 3));

    // 输入新邮箱并完成改绑
    await tester.enterText(find.byType(TextField).first, 'new@feiyang.ac.cn');
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送验证码'));
    await tester.pumpAndSettle();
    expect(
      adapter.requests.any((r) => r.uri.queryParameters['route'] == 'email/send'),
      isTrue,
    );

    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认更换'));
    await tester.pumpAndSettle();

    expect(find.text('当前 new@feiyang.ac.cn · 点按换绑'), findsOneWidget);
    expect(
      adapter.requests.where((r) => r.uri.queryParameters['route'] == 'account/summary').length,
      greaterThanOrEqualTo(2),
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('AccountPage 微信解绑：已绑手机号可确认解绑并刷新为未绑定', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var wechatBound = true;
    final adapter = _FakeAdapter((options) async {
      final route = options.uri.queryParameters['route'];
      if (route == 'account/summary') {
        return _json({
          'success': true,
          'identity': {
            'id': 2104,
            'nickname': '测试同学',
            'campus': '江安',
            'phone_masked': '138****0001',
            'has_phone': true,
            'wechat_bound': wechatBound,
            'wechat_bound_at': wechatBound ? '2026-12-20' : null,
            'email': 'old@feiyang.ac.cn',
            'role': 'user',
            'is_admin': false,
            'is_technician': false,
            'department': '无',
            'member_since': '2024-09-01',
          },
          'passkey_count': 0,
        });
      }
      if (route == 'account/unbind_wechat') {
        wechatBound = false;
        return _json({'success': true, 'message': '已解绑微信', 'unbound_count': 1});
      }
      return _json({'success': false, 'message': 'unexpected route $route'}, 404);
    });
    AccountCenterService.instance.debugAttachAdapter(adapter);

    final auth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(UserModel(uid: '1', id: '1', role: 'user'));
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(theme: FyTheme.light(), home: const AccountPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('微信小程序'), findsOneWidget);
    expect(find.text('已绑定（2026-12-20）· 点按解绑'), findsOneWidget);

    await tester.tap(find.text('微信小程序'));
    await tester.pumpAndSettle();
    expect(find.text('解绑微信'), findsOneWidget);
    await tester.tap(find.text('确认解绑'));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any((r) => r.uri.queryParameters['route'] == 'account/unbind_wechat'),
      isTrue,
    );
    expect(find.text('未绑定 · 在小程序验证同一手机号自动绑定'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('AccountPage 微信解绑：未绑定手机号时拦截并提示', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final adapter = _FakeAdapter((options) async {
      final route = options.uri.queryParameters['route'];
      if (route == 'account/summary') {
        return _json({
          'success': true,
          'identity': {
            'id': 2105,
            'nickname': '仅微信用户',
            'campus': '江安',
            'phone_masked': '',
            'has_phone': false,
            'wechat_bound': true,
            'wechat_bound_at': '2026-12-20',
            'email': null,
            'role': 'user',
            'is_admin': false,
            'is_technician': false,
            'department': '无',
            'member_since': '2024-09-01',
          },
          'passkey_count': 0,
        });
      }
      return _json({'success': false, 'message': 'unexpected route $route'}, 404);
    });
    AccountCenterService.instance.debugAttachAdapter(adapter);

    final auth = AuthProvider()
      ..setJwtSessionForTest()
      ..setUserForTest(UserModel(uid: '2', id: '2', role: 'user'));
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(theme: FyTheme.light(), home: const AccountPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('微信小程序'));
    await tester.pumpAndSettle();

    expect(find.text('请先绑定手机号后再解绑微信'), findsOneWidget);
    expect(
      adapter.requests.any((r) => r.uri.queryParameters['route'] == 'account/unbind_wechat'),
      isFalse,
    );
    await tester.pump(const Duration(seconds: 4));
  });
}
