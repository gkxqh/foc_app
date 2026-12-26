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
import 'package:foc_app/services/volunteer_service.dart';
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

ResponseBody _json(Object body, int status) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

const _me = {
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
      'reviewer': ['维修部'],
      'minister': [],
      'operator': false,
      'statistician': [],
    },
  },
  'auth': 'bearer',
  'categories': ['修机贡献', '活动参与', '行政事务'],
  'departments': ['维修部', '研发部'],
};

const _scores = {
  'today': '2026-12-23',
  'year': 2026,
  'semesterStart': '2026-08-01',
  'semesterEnd': '2027-02-01',
  'semesterLabel': '2026 秋季',
  'month': '2026-12',
  'total': 27.5,
  'semesterTotal': 20,
  'monthTotal': 7.5,
  'semesterAdjustment': 1.5,
  'pending': 2,
  'approvedCount': 3,
  'activeDays': 2,
  'entries': [
    {
      'id': 'a1',
      'kind': 'correction',
      'amount': 1.5,
      'effective_on': '2026-11-20',
      'category': '行政事务',
      'reason': '补录',
    },
    {
      'id': 'a2',
      'kind': 'deduction',
      'amount': -2,
      'effective_on': '2026-12-01',
      'category': '',
      'reason': '违规扣分',
    },
  ],
  'contributions': [
    {
      'id': 'c1',
      'date': '2026-12-05',
      'activity': '迎新志愿',
      'category': '活动参与',
      'points': 7.5,
    },
  ],
  'categories': {'修机贡献': 12.5, '活动参与': 7.5, '行政事务': 0},
};

Widget _host(AuthProvider auth) => ChangeNotifierProvider<AuthProvider>.value(
  value: auth,
  child: MaterialApp(theme: FyTheme.light(), home: const VolunteerPage()),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 900));
}

/// 放大测试视口，让整页（含明细列表）一次性布局，避免懒构建导致误判。
Future<void> _pumpPage(WidgetTester tester, AuthProvider auth) async {
  await tester.binding.setSurfaceSize(const Size(430, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_host(auth));
  await _settle(tester);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('JWT 会话：展示总览、分类积分与合并明细', (tester) async {
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me, 200);
      return _json(_scores, 200);
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('志愿积分'), findsOneWidget);
    expect(find.text('测试同学'), findsOneWidget);
    expect(find.text('20260001 · 维修部'), findsOneWidget);
    expect(find.text('审批员'), findsOneWidget);
    expect(find.text('累计积分 TOTAL'), findsOneWidget);
    expect(find.text('27.5'), findsOneWidget);
    expect(find.text('2026 秋季 分类积分'), findsOneWidget);
    expect(find.text('修机贡献'), findsOneWidget);
    expect(find.text('12.5'), findsOneWidget);
    expect(find.text('2026-12 · 当月 +7.5 分'), findsOneWidget);
    expect(
      find.text('有 2 条志愿申请正在审批中，通过后计入积分。'),
      findsOneWidget,
    );

    // 明细：已通过申请与调整合并，按日期倒序
    expect(find.text('迎新志愿'), findsOneWidget);
    expect(find.text('补录'), findsOneWidget);
    expect(find.text('违规扣分'), findsOneWidget);
    expect(find.text('积分更正'), findsOneWidget);
    expect(find.text('制度扣分'), findsOneWidget);
    expect(find.text('+7.5'), findsOneWidget);
    expect(find.text('-2'), findsOneWidget);
    expect(
      find.text('${_scores['semesterLabel']} · 已通过 3 次 · 活跃 2 天'),
      findsOneWidget,
    );

    // 两个接口均带 Bearer，不带 Cookie / CSRF
    expect(adapter.requests, hasLength(2));
    for (final req in adapter.requests) {
      expect(req.headers['Authorization'], 'Bearer test-access-token');
      expect(req.headers['Cookie'], isNull);
      expect(req.headers['X-CSRF-Token'], isNull);
    }
  });

  testWidgets('切换月份：请求 ?month= 并更新当月积分', (tester) async {
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me, 200);
      final month = options.uri.queryParameters['month'];
      if (month == '2026-11') {
        return _json({..._scores, 'month': '2026-11', 'monthTotal': 5}, 200);
      }
      return _json(_scores, 200);
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('2026-11 · 当月 +5 分'), findsOneWidget);
    final monthReq = adapter.requests.firstWhere(
      (r) => r.uri.queryParameters['month'] == '2026-11',
    );
    expect(monthReq.uri.path, endsWith('/scores/me'));

    // 下个月是当前月（2026-12），从 2026-11 点下一月应回到 2026-12
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('2026-12 · 当月 +7.5 分'), findsOneWidget);
  });

  testWidgets('403 unbound：提示联系管理员绑定，可刷新', (tester) async {
    final adapter = _FakeAdapter(
      (_) async => _json({
        'error': '该飞扬账号尚未绑定志愿积分门户账号',
        'code': 'unbound',
      }, 403),
    );
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('飞扬账号尚未绑定志愿积分门户'), findsOneWidget);
    expect(find.textContaining('请联系管理员'), findsOneWidget);
    expect(find.text('打开网页端认领'), findsNothing);
    expect(find.text('管理员已完成绑定？点击此处刷新'), findsOneWidget);
  });

  testWidgets('403 account_disabled：提示账号停用', (tester) async {
    final adapter = _FakeAdapter(
      (_) async => _json({
        'error': '志愿积分门户账号已停用，请联系门户管理员',
        'code': 'account_disabled',
      }, 403),
    );
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('志愿积分门户账号已停用'), findsOneWidget);
    expect(find.text('志愿积分门户账号已停用，请联系门户管理员'), findsOneWidget);
  });

  testWidgets('旧版登录（legacy token）：引导使用飞扬账号登录，不发请求', (tester) async {
    final adapter = _FakeAdapter((_) async => _json({}, 500));
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setLegacySessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('请使用飞扬账号登录'), findsOneWidget);
    expect(find.text('去登录'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('未登录：提示先登录，不发请求', (tester) async {
    final adapter = _FakeAdapter((_) async => _json({}, 500));
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider();
    await _pumpPage(tester, auth);

    expect(find.text('请先登录飞扬账号'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('503：显示加载失败，点重试后恢复', (tester) async {
    var fail = true;
    final adapter = _FakeAdapter((options) async {
      if (fail) {
        return _json({
          'error': '统一身份认证暂不可用，请稍后再试',
          'code': 'fy_auth_unavailable',
        }, 503);
      }
      if (options.uri.path.endsWith('/auth/me')) return _json(_me, 200);
      return _json(_scores, 200);
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('积分加载失败'), findsOneWidget);
    expect(find.text('统一身份认证暂不可用，请稍后再试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('重试'));
    await _settle(tester);
    expect(find.text('测试同学'), findsOneWidget);
    expect(find.text('累计积分 TOTAL'), findsOneWidget);
  });

  testWidgets('空明细：展示空态而非空白列表', (tester) async {
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me, 200);
      return _json({
        ..._scores,
        'total': 0,
        'semesterTotal': 0,
        'monthTotal': 0,
        'pending': 0,
        'approvedCount': 0,
        'activeDays': 0,
        'entries': <Object>[],
        'contributions': <Object>[],
        'categories': {'修机贡献': 0, '活动参与': 0, '行政事务': 0},
      }, 200);
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    final auth = AuthProvider()..setJwtSessionForTest();
    await _pumpPage(tester, auth);

    expect(find.text('暂无积分记录'), findsOneWidget);
    expect(find.text('有 0 条志愿申请正在审批中，通过后计入积分。'), findsNothing);
  });
}
