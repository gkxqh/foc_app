import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/fy/fy_theme.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/providers/config_provider.dart';
import 'package:foc_app/providers/ticket_provider.dart';
import 'package:foc_app/services/volunteer_service.dart';
import 'package:foc_app/services/widget_link_service.dart';
import 'package:foc_app/views/auth/complete_profile_page.dart';
import 'package:foc_app/views/auth/login_page.dart';
import 'package:foc_app/views/tickets/repair_terms_page.dart';
import 'package:foc_app/views/tickets/submit_ticket_page.dart';
import 'package:foc_app/views/volunteer/volunteer_page.dart';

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

Map<String, dynamic> _meJson() => {
  'user': {
    'id': 'u-1',
    'student_no': '20260001',
    'name': '测试同学',
    'department': '维修部',
    'must_change': false,
    'active': true,
    'created_at': '2026-09-01T00:00:00.000Z',
    'roles': {
      'admin': false,
      'reviewer': <String>[],
      'minister': <String>[],
      'operator': false,
      'statistician': <String>[],
    },
  },
  'auth': 'bearer',
  'categories': ['修机贡献', '活动参与'],
  'departments': ['维修部', '研发部'],
};

Map<String, dynamic> _scoresJson() => {
  'today': '2026-12-25',
  'year': 2026,
  'semesterStart': '2026-08-01',
  'semesterEnd': '2027-02-01',
  'semesterLabel': '2026 秋季',
  'month': '2026-12',
  'total': 6,
  'semesterTotal': 4,
  'monthTotal': 2,
  'semesterAdjustment': 0,
  'pending': 0,
  'approvedCount': 2,
  'activeDays': 2,
  'entries': <dynamic>[],
  'contributions': <dynamic>[],
  'categories': {'修机贡献': 4, '活动参与': 0},
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('CompleteProfilePage 跳过仅 pop 自身，保留中间调用页', (tester) async {
    final auth = AuthProvider()..setJwtSessionForTest();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: FyTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: Column(
                        children: [
                          const Text('中间业务页'),
                          ElevatedButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CompleteProfilePage(),
                              ),
                            ),
                            child: const Text('去完善资料'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('去中间页'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('去中间页'));
    await tester.pumpAndSettle();
    expect(find.text('中间业务页'), findsOneWidget);

    await tester.tap(find.text('去完善资料'));
    await tester.pumpAndSettle();
    expect(find.text('完善资料'), findsOneWidget);

    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();
    expect(find.text('中间业务页'), findsOneWidget);
    expect(find.text('完善资料'), findsNothing);
  });

  testWidgets('VolunteerPage 未登录态点击去登录并返回后自动重载', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_meJson());
      return _json(_scoresJson());
    });
    VolunteerService.instance.debugAttachAdapter(adapter);

    final auth = AuthProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: FyTheme.light(),
          home: const VolunteerPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('请先登录飞扬账号'), findsOneWidget);

    await tester.tap(find.text('去登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LoginPage), findsOneWidget);

    // 模拟登录成功并返回 VolunteerPage
    auth.setJwtSessionForTest();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(LoginPage), findsNothing);
    expect(find.text('请先登录飞扬账号'), findsNothing);
    expect(find.text('测试同学'), findsOneWidget);
    expect(adapter.requests.any((r) => r.uri.path.endsWith('/auth/me')), isTrue);
    expect(adapter.requests.any((r) => r.uri.path.endsWith('/scores/me')), isTrue);
  });

  testWidgets('RepairTermsPage.openFlow 同意后进表单，返回时直接回调用页且 await 完整结束', (tester) async {
    final auth = AuthProvider()..setJwtSessionForTest();
    final config = ConfigProvider();
    final tickets = TicketProvider();
    var flowDone = false;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConfigProvider>.value(value: config),
          ChangeNotifierProvider<TicketProvider>.value(value: tickets),
        ],
        child: MaterialApp(
          theme: FyTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  await RepairTermsPage.openFlow(context);
                  flowDone = true;
                },
                child: const Text('发起报修'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('发起报修'));
    await tester.pumpAndSettle();
    expect(find.byType(RepairTermsPage), findsOneWidget);

    // 滚动条款到底部并勾选同意
    final scrollable = find.byType(SingleChildScrollView);
    await tester.drag(scrollable, const Offset(0, -10000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我已阅读并同意上述报修须知与服务条款'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('我已知晓并同意，开始报修'));
    await tester.pumpAndSettle();

    expect(find.byType(SubmitTicketPage), findsOneWidget);
    expect(find.byType(RepairTermsPage), findsNothing);
    expect(flowDone, isFalse);

    // 从表单返回应直接回到调用页，且 openFlow 此时才完成
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('发起报修'), findsOneWidget);
    expect(flowDone, isTrue);
  });

  testWidgets('WidgetLinkService /report 未登录时先弹登录，登录后自动续跳报修须知', (tester) async {
    final auth = AuthProvider();
    final config = ConfigProvider();
    final tickets = TicketProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConfigProvider>.value(value: config),
          ChangeNotifierProvider<TicketProvider>.value(value: tickets),
        ],
        child: MaterialApp(
          navigatorKey: WidgetLinkService.navigatorKey,
          theme: FyTheme.light(),
          home: const Scaffold(body: Text('首页')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final future = WidgetLinkService.handleUri(
      Uri.parse('focapp://widget/report'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LoginPage), findsOneWidget);

    // 模拟登录成功并返回
    auth.setJwtSessionForTest();
    WidgetLinkService.navigatorKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(RepairTermsPage), findsOneWidget);

    // 关闭报修须知页让 future 正常结束
    WidgetLinkService.navigatorKey.currentState!.pop();
    await future;
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
  });
}
