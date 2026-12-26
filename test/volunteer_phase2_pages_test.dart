import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/fy/fy_button.dart';
import 'package:foc_app/fy/fy_theme.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/services/volunteer_service.dart';
import 'package:foc_app/views/volunteer/volunteer_application_detail_page.dart';
import 'package:foc_app/views/volunteer/volunteer_applications_page.dart';
import 'package:foc_app/views/volunteer/volunteer_event_detail_page.dart';
import 'package:foc_app/views/volunteer/volunteer_events_page.dart';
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

Map<String, dynamic> _me({List<String> reviewer = const [], bool operator = false, List<String> statistician = const []}) => {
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
      'reviewer': reviewer,
      'minister': <String>[],
      'operator': operator,
      'statistician': statistician,
    },
  },
  'auth': 'bearer',
  'categories': ['修机贡献', '活动参与'],
  'departments': ['维修部', '研发部'],
};

Map<String, dynamic> _app({
  String id = 'app-1',
  String status = 'DRAFT',
  bool canEdit = true,
  bool canReview = false,
  bool canCopy = false,
  String activity = '迎新志愿',
  bool event = false,
}) => {
  'id': id,
  'member': {
    'id': 'u-1',
    'name': '测试同学',
    'studentNo': '20260001',
    'department': '维修部',
  },
  'reporter': {'id': 'u-1', 'name': '测试同学'},
  'eventId': event ? 'e1' : null,
  'category': '活动参与',
  'department': '维修部',
  'completedOn': '2026-12-20',
  'points': 2,
  'status': status,
  'activity': activity,
  'basis': '参加活动',
  'metrics': <String, dynamic>{},
  'reviewNote': '',
  'reviewedAt': '',
  'submittedAt': '',
  'dueAt': '',
  'overdue': false,
  'lastError': '',
  'originalId': '',
  'instanceCode': '',
  'files': [
    {'id': 'f1', 'name': 'photo.jpg', 'size': 2048, 'mime': 'image/jpeg', 'url': 'api/portal/applications/app-1/files/f1'},
  ],
  'publicFiles': <dynamic>[],
  'canEdit': canEdit,
  'canReview': canReview,
  'canRetry': false,
  'canCancel': false,
  'canCopy': canCopy,
};

Widget _host(Widget page) {
  final auth = AuthProvider()..setJwtSessionForTest();
  return ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: MaterialApp(theme: FyTheme.light(), home: page),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 900));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('总览快捷入口：按角色显示新建/申请/待初审/活动管理', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) {
        return _json(_me(reviewer: ['维修部'], statistician: ['维修部']));
      }
      return _json({
        'today': '2026-12-23',
        'year': 2026,
        'semesterStart': '2026-08-01',
        'semesterEnd': '2027-02-01',
        'semesterLabel': '2026 秋季',
        'month': '2026-12',
        'total': 0,
        'semesterTotal': 0,
        'monthTotal': 0,
        'semesterAdjustment': 0,
        'pending': 0,
        'approvedCount': 0,
        'activeDays': 0,
        'entries': <dynamic>[],
        'contributions': <dynamic>[],
        'categories': {'修机贡献': 0, '活动参与': 0},
      });
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerPage()));
    await _settle(tester);
    expect(find.text('新建申请'), findsOneWidget);
    expect(find.text('我的申请'), findsOneWidget);
    expect(find.text('待我初审'), findsOneWidget);
    expect(find.text('活动管理'), findsOneWidget);
  });

  testWidgets('申请列表：展示状态/分值/材料并支持筛选', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me());
      return _json({
        'items': [_app()],
        'total': 1,
        'page': 1,
        'pageSize': 50,
      });
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerApplicationsPage()));
    await _settle(tester);
    expect(find.text('我的申请'), findsOneWidget);
    expect(find.text('迎新志愿'), findsWidgets);
    expect(find.text('草稿'), findsWidgets);
    expect(find.text('+2 分'), findsOneWidget);
    expect(
      adapter.requests.where((r) => r.uri.path.endsWith('/applications')).single,
      isNotNull,
    );

    await tester.tap(find.text('已通过'));
    await _settle(tester);
    final listReq = adapter.requests.lastWhere((r) => r.uri.path.endsWith('/applications'));
    expect(listReq.uri.queryParameters['status'], 'APPROVED');
  });

  testWidgets('待初审队列：只显示可审核项并提供通过/退回', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me(reviewer: ['维修部']));
      return _json({
        'items': [
          _app(id: 'r1', status: 'REVIEW', canEdit: false, canReview: true, event: true),
          _app(id: 'r2', status: 'REVIEW', canEdit: false, canReview: false, event: true),
        ],
        'total': 2,
        'page': 1,
        'pageSize': 50,
      });
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerApplicationsPage(reviewQueue: true)));
    await _settle(tester);
    expect(find.text('待初审'), findsWidgets);
    expect(find.text('通过'), findsOneWidget);
    expect(find.text('退回'), findsOneWidget);
    final listReq = adapter.requests.lastWhere((r) => r.uri.path.endsWith('/applications'));
    expect(listReq.uri.queryParameters['status'], 'REVIEW');
    expect(listReq.uri.queryParameters.containsKey('mine'), isFalse);
  });

  testWidgets('申请详情：展示材料，提交草稿后状态更新', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) return _json(_me());
      if (options.method == 'POST' && options.uri.path.endsWith('/submit')) {
        return _json(_app(status: 'WAITING', canEdit: false));
      }
      return _json(_app());
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerApplicationDetailPage(id: 'app-1')));
    await _settle(tester);
    expect(find.text('申请详情'), findsOneWidget);
    expect(find.text('迎新志愿'), findsWidgets);
    expect(find.text('photo.jpg'), findsOneWidget);
    expect(find.text('提交申请'), findsOneWidget);
    expect(find.text('编辑草稿'), findsOneWidget);

    await tester.tap(find.text('提交申请'));
    await _settle(tester);
    expect(find.text('提交申请'), findsWidgets);
    await tester.tap(find.widgetWithText(FyButton, '提交').last);
    await _settle(tester);
    expect(
      adapter.requests.any(
        (r) => r.method == 'POST' && r.uri.path.endsWith('/applications/app-1/submit'),
      ),
      isTrue,
    );
    expect(find.text('待推送'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('活动列表：统计员可见新建按钮与活动统计', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) {
        return _json(_me(statistician: ['维修部']));
      }
      return _json({
        'items': [
          {
            'id': 'e1',
            'name': '秋季大修',
            'type': 'repair',
            'department': '维修部',
            'starts_on': '2026-12-10',
            'ends_on': '2026-12-12',
            'count': 3,
            'approved': 1,
          },
        ],
        'total': 1,
        'page': 1,
        'pageSize': 50,
      });
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerEventsPage()));
    await _settle(tester);
    expect(find.text('活动管理'), findsOneWidget);
    expect(find.text('秋季大修'), findsOneWidget);
    expect(find.text('1/3 已通过'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('活动详情：展示名单/材料与统计员操作', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 2300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      if (options.uri.path.endsWith('/auth/me')) {
        return _json(_me(statistician: ['维修部']));
      }
      return _json({
        'id': 'e1',
        'name': '秋季大修',
        'type': 'repair',
        'department': '维修部',
        'starts_on': '2026-12-10',
        'ends_on': '2026-12-12',
        'files': [
          {'id': 'ef1', 'name': 'event.pdf', 'size': 100, 'mime': 'application/octet-stream', 'url': 'u'},
        ],
        'applications': {
          'items': [
            _app(id: 'a1', status: 'DRAFT', event: true),
          ],
          'total': 1,
          'page': 1,
          'pageSize': 50,
        },
        'counts': {'DRAFT': 1},
      });
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(_host(const VolunteerEventDetailPage(id: 'e1')));
    await _settle(tester);
    expect(find.text('活动详情'), findsOneWidget);
    expect(find.text('秋季大修'), findsOneWidget);
    expect(find.text('event.pdf'), findsOneWidget);
    expect(find.text('编辑活动'), findsOneWidget);
    expect(find.text('添加记录'), findsOneWidget);
    expect(find.text('提交全部草稿'), findsOneWidget);
    expect(find.text('测试同学 · 活动参与'), findsOneWidget);
    expect(find.widgetWithText(FyButton, '提交'), findsOneWidget);
  });

  testWidgets('重新申报后编辑草稿并保存：详情页保持新草稿且不再拉取旧 ID', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _FakeAdapter((options) async {
      final path = options.uri.path;
      if (path.endsWith('/auth/me')) return _json(_me());
      if (options.method == 'POST' && path.endsWith('/applications/app-old/copy')) {
        return _json(
          _app(
            id: 'app-new',
            status: 'DRAFT',
            canEdit: true,
            canCopy: false,
            activity: '旧事项',
          ),
          201,
        );
      }
      if (options.method == 'PATCH' && path.endsWith('/applications/app-new')) {
        return _json(
          _app(
            id: 'app-new',
            status: 'DRAFT',
            canEdit: true,
            canCopy: false,
            activity: '已修改事项',
          ),
        );
      }
      if (options.method == 'GET' && path.endsWith('/applications/app-new')) {
        return _json(
          _app(
            id: 'app-new',
            status: 'DRAFT',
            canEdit: true,
            canCopy: false,
            activity: '已修改事项',
          ),
        );
      }
      if (options.method == 'GET' && path.endsWith('/applications/app-old')) {
        return _json(
          _app(
            id: 'app-old',
            status: 'CANCELED',
            canEdit: false,
            canCopy: true,
            activity: '旧事项',
          ),
        );
      }
      return _json({'error': 'unexpected request: ${options.method} $path'}, 404);
    });
    VolunteerService.instance.debugAttachAdapter(adapter);
    await tester.pumpWidget(
      _host(const VolunteerApplicationDetailPage(id: 'app-old')),
    );
    await _settle(tester);
    expect(find.text('已撤回'), findsOneWidget);
    expect(find.text('旧事项'), findsWidgets);
    expect(find.text('重新申报'), findsOneWidget);

    await tester.tap(find.text('重新申报'));
    await _settle(tester);
    expect(find.text('编辑草稿'), findsOneWidget);
    expect(find.text('草稿'), findsOneWidget);

    await tester.tap(find.text('编辑草稿'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, '旧事项'), '已修改事项');
    await tester.tap(find.text('保存修改'));
    await _settle(tester);

    final getRequests = adapter.requests
        .where(
          (r) =>
              r.method == 'GET' &&
              r.uri.path.contains('/applications/'),
        )
        .toList();
    expect(getRequests.last.uri.path, endsWith('/applications/app-new'));
    expect(find.text('已修改事项'), findsWidgets);
    expect(find.text('草稿'), findsOneWidget);
    expect(find.text('已撤回'), findsNothing);
    expect(find.text('旧事项'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });
}
