import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:foc_app/services/volunteer_service.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions options, int attempt)
      respond;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return await respond(options, requests.length);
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

const _meBody = {
  'user': {
    'id': 'u-1',
    'student_no': '20260001',
    'name': '测试同学',
    'department': '维修部',
    'must_change': false,
    'active': true,
    'created_at': '2026-09-01T00:00:00.000Z',
    'avatarUrl': null,
    'roles': {
      'admin': false,
      'reviewer': ['维修部'],
      'minister': [],
      'operator': false,
      'statistician': [],
    },
  },
  'auth': 'bearer',
  'categories': ['修机贡献', '活动参与'],
  'departments': ['维修部', '研发部'],
};

const _scoresBody = {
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
      'reason': '制度扣分',
    },
    {
      'id': 'a3',
      'kind': 'history',
      'amount': 3,
      'effective_on': '2026-08-10',
      'category': '修机贡献',
      'reason': '历史认定',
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
  'categories': {
    '修机贡献': 12.5,
    '活动参与': 7.5,
    '行政事务': 0,
  },
};

void main() {
  late _FakeAdapter adapter;
  late VolunteerService service;
  String? token;
  var refreshCalls = 0;
  var refreshResult = false;
  void Function()? onRefresh;

  setUp(() {
    token = 'tok-1';
    refreshCalls = 0;
    refreshResult = false;
    onRefresh = null;
    service = VolunteerService.instance..debugAttachAdapter(
      adapter = _FakeAdapter((options, attempt) async => _json({}, 500)),
    );
  });

  void bindService() {
    service.bind(
      token: () => token,
      refresh: () async {
        refreshCalls++;
        onRefresh?.call();
        return refreshResult;
      },
    );
  }

  test('me：GET /auth/me 带 Bearer，解析用户、角色与分类', () async {
    adapter = _FakeAdapter((_, _) async => _json(_meBody, 200));
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.ok);
    final me = res.data!;
    expect(me.user.name, '测试同学');
    expect(me.user.studentNo, '20260001');
    expect(me.user.department, '维修部');
    expect(me.user.roles.reviewer, ['维修部']);
    expect(me.user.roles.labels, ['审批员']);
    expect(me.categories, ['修机贡献', '活动参与']);
    expect(me.departments, ['维修部', '研发部']);

    final req = adapter.requests.single;
    expect(req.method, 'GET');
    expect(
      req.uri.toString(),
      'https://app.feiyang.ac.cn/approval/api/portal/auth/me',
    );
    expect(req.headers['Authorization'], 'Bearer tok-1');
    expect(req.headers['Cookie'], isNull);
    expect(req.headers['X-CSRF-Token'], isNull);
  });

  test('scores：传 month 查询参数并解析总览、明细与分类', () async {
    adapter = _FakeAdapter((_, _) async => _json(_scoresBody, 200));
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.scores(month: '2026-11');
    expect(res.ok, isTrue);
    final s = res.data!;
    expect(s.total, 27.5);
    expect(s.semesterTotal, 20);
    expect(s.monthTotal, 7.5);
    expect(s.semesterLabel, '2026 秋季');
    expect(s.pending, 2);
    expect(s.approvedCount, 3);
    expect(s.activeDays, 2);
    expect(s.semesterAdjustment, 1.5);
    expect(s.entries.map((e) => e.kindLabel).toList(), [
      '积分更正',
      '制度扣分',
      '历史积分',
    ]);
    expect(s.entries[1].amount, -2);
    expect(s.contributions.single.activity, '迎新志愿');
    expect(s.categories['修机贡献'], 12.5);
    expect(s.categories['行政事务'], 0);

    final req = adapter.requests.single;
    expect(
      req.uri.toString(),
      'https://app.feiyang.ac.cn/approval/api/portal/scores/me?month=2026-11',
    );
  });

  test('scores：未传 month 时不带查询参数；数值字符串/整数宽容解析', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        ..._scoresBody,
        'total': '12.5',
        'monthTotal': 3,
        'pending': '4',
        'categories': {'修机贡献': '2'},
      }, 200),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.scores();
    expect(res.ok, isTrue);
    expect(res.data!.total, 12.5);
    expect(res.data!.monthTotal, 3.0);
    expect(res.data!.pending, 4);
    expect(res.data!.categories['修机贡献'], 2.0);
    expect(adapter.requests.single.uri.queryParameters, isEmpty);
  });

  test('401 invalid_token：续期一次后用新令牌重试成功', () async {
    token = 'tok-old';
    refreshResult = true;
    onRefresh = () => token = 'tok-new';
    adapter = _FakeAdapter((options, attempt) async {
      if (attempt == 1) return _json({}, 401);
      return _json(_meBody, 200);
    });
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.ok, isTrue);
    expect(refreshCalls, 1);
    expect(adapter.requests, hasLength(2));
    expect(adapter.requests[0].headers['Authorization'], 'Bearer tok-old');
    expect(adapter.requests[1].headers['Authorization'], 'Bearer tok-new');
  });

  test('401 且续期被拒、令牌已清空：unauthorized', () async {
    token = 'tok-old';
    refreshResult = false;
    onRefresh = () => token = null;
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'error': '飞扬账号登录已过期，请重新登录',
        'code': 'invalid_token',
      }, 401),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.scores();
    expect(res.status, VolunteerStatus.unauthorized);
    expect(res.message, '飞扬账号登录已过期，请重新登录');
    expect(adapter.requests, hasLength(1));
  });

  test('401 且续期未成功但令牌仍在：unavailable（保留会话可重试）', () async {
    token = 'tok-old';
    refreshResult = false;
    adapter = _FakeAdapter(
      (_, _) async => _json({'code': 'invalid_token'}, 401),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.scores();
    expect(res.status, VolunteerStatus.unavailable);
    expect(adapter.requests, hasLength(1));
  });

  test('续期成功后重试仍 401：unauthorized，不再续期第二次', () async {
    token = 'tok-old';
    refreshResult = true;
    onRefresh = () => token = 'tok-new';
    adapter = _FakeAdapter((_, _) async => _json({'error': 'nope'}, 401));
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.unauthorized);
    expect(refreshCalls, 1);
    expect(adapter.requests, hasLength(2));
  });

  test('403 unbound：映射为 unbound 并保留服务端文案', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'error': '该飞扬账号尚未绑定志愿积分门户账号',
        'code': 'unbound',
      }, 403),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.unbound);
    expect(res.message, '该飞扬账号尚未绑定志愿积分门户账号');
    expect(res.code, 'unbound');
  });

  test('403 account_disabled：映射为 accountDisabled', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'error': '志愿积分门户账号已停用',
        'code': 'account_disabled',
      }, 403),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.accountDisabled);
  });

  test('503：unavailable', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'error': '统一身份认证暂不可用',
        'code': 'fy_auth_unavailable',
      }, 503),
    );
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.unavailable);
    expect(res.message, '统一身份认证暂不可用');
  });

  test('网络异常：unavailable，不误判为登录失效', () async {
    adapter = _FakeAdapter((options, _) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('offline'),
      );
    });
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.scores();
    expect(res.status, VolunteerStatus.unavailable);
    expect(res.message, contains('网络异常'));
  });

  test('200 但缺少 user：解析失败按 error 返回', () async {
    adapter = _FakeAdapter((_, _) async => _json({'auth': 'bearer'}, 200));
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.error);
    expect(res.message, '积分数据格式异常，请稍后重试');
  });

  test('无令牌：直接 unauthorized，不发请求', () async {
    token = null;
    adapter = _FakeAdapter((_, _) async => _json(_meBody, 200));
    service.debugAttachAdapter(adapter);
    bindService();

    final res = await service.me();
    expect(res.status, VolunteerStatus.unauthorized);
    expect(adapter.requests, isEmpty);
  });
}
