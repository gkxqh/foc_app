import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:foc_app/models/volunteer_models.dart';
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

Map<String, dynamic> _appJson({
  String id = 'app-1',
  String status = 'DRAFT',
  bool canEdit = true,
  bool canReview = false,
  bool canCopy = false,
}) => {
  'id': id,
  'member': {
    'id': 'u-1',
    'name': '测试同学',
    'studentNo': '20260001',
    'department': '维修部',
  },
  'reporter': {'id': 'u-1', 'name': '测试同学'},
  'eventId': null,
  'category': '活动参与',
  'department': '维修部',
  'completedOn': '2026-12-20',
  'points': 2,
  'status': status,
  'activity': '迎新志愿',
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
    {'id': 'f1', 'name': 'photo.jpg', 'size': 1024, 'mime': 'image/jpeg', 'url': 'api/portal/applications/app-1/files/f1'},
  ],
  'publicFiles': <dynamic>[],
  'canEdit': canEdit,
  'canReview': canReview,
  'canRetry': false,
  'canCancel': false,
  'canCopy': canCopy,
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
      adapter = _FakeAdapter((_, _) async => _json({}, 500)),
    );
    service.bind(
      token: () => token,
      refresh: () async {
        refreshCalls++;
        onRefresh?.call();
        return refreshResult;
      },
    );
  });

  test('applications：mine/status/q 查询参数与列表解析', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'items': [_appJson()],
        'total': 1,
        'page': 1,
        'pageSize': 50,
      }, 200),
    );
    service.debugAttachAdapter(adapter);
    final res = await service.applications(mine: true, status: 'DRAFT', q: ' 迎新 ');
    expect(res.ok, isTrue);
    expect(res.data!.total, 1);
    expect(res.data!.items.single.activity, '迎新志愿');
    expect(res.data!.items.single.canEdit, isTrue);
    expect(res.data!.items.single.files.single.isImage, isTrue);
    final req = adapter.requests.single;
    expect(req.method, 'GET');
    expect(req.uri.path, '/approval/api/portal/applications');
    expect(req.uri.queryParameters, {
      'mine': '1',
      'status': 'DRAFT',
      'q': '迎新',
      'page': '1',
      'pageSize': '50',
    });
    expect(req.headers['Authorization'], 'Bearer tok-1');
    expect(req.headers['Cookie'], isNull);
    expect(req.headers['X-CSRF-Token'], isNull);
  });

  test('applications：mine=false 时不带 mine 且可解析待审标记', () async {
    adapter = _FakeAdapter(
      (_, _) async => _json({
        'items': [_appJson(status: 'REVIEW', canEdit: false, canReview: true)],
        'total': 1,
        'page': 1,
        'pageSize': 50,
      }, 200),
    );
    service.debugAttachAdapter(adapter);
    final res = await service.applications(mine: false, status: 'REVIEW');
    expect(res.ok, isTrue);
    expect(res.data!.items.single.status, VolunteerApplicationStatus.review);
    expect(res.data!.items.single.canReview, isTrue);
    expect(adapter.requests.single.uri.queryParameters.containsKey('mine'), isFalse);
  });

  test('create/update/submit：POST、PATCH 路径与 JSON 体', () async {
    adapter = _FakeAdapter((options, _) async {
      if (options.method == 'POST') return _json(_appJson(), 201);
      return _json(_appJson(status: 'WAITING', canEdit: false), 200);
    });
    service.debugAttachAdapter(adapter);
    final created = await service.createApplication({
      'activity': '迎新志愿',
      'category': '活动参与',
      'department': '维修部',
      'completedOn': '2026-12-20',
      'points': 2,
      'basis': '参加活动',
    });
    expect(created.ok, isTrue);
    expect(adapter.requests[0].method, 'POST');
    expect(adapter.requests[0].uri.path, '/approval/api/portal/applications');
    expect((adapter.requests[0].data as Map)['activity'], '迎新志愿');

    final updated = await service.updateApplication('app-1', {'points': 3});
    expect(updated.ok, isTrue);
    expect(adapter.requests[1].method, 'PATCH');
    expect(adapter.requests[1].uri.path, '/approval/api/portal/applications/app-1');
    expect((adapter.requests[1].data as Map)['points'], 3);

    final submitted = await service.submitApplication('app-1');
    expect(submitted.ok, isTrue);
    expect(adapter.requests[2].method, 'POST');
    expect(adapter.requests[2].uri.path, '/approval/api/portal/applications/app-1/submit');
  });

  test('copy/cancel/retry/refresh/extend：动作端点', () async {
    adapter = _FakeAdapter((_, _) async => _json(_appJson(status: 'CANCELED', canEdit: false, canCopy: true), 200));
    service.debugAttachAdapter(adapter);
    await service.copyApplication('app-1');
    await service.cancelApplication('app-1');
    await service.retryApplication('app-1');
    await service.refreshApplication('app-1');
    await service.extendApplication('app-1', dueOn: '2026-12-30', note: '补充材料');
    expect(adapter.requests.map((r) => r.uri.path).toList(), [
      '/approval/api/portal/applications/app-1/copy',
      '/approval/api/portal/applications/app-1/cancel',
      '/approval/api/portal/applications/app-1/retry',
      '/approval/api/portal/applications/app-1/refresh',
      '/approval/api/portal/applications/app-1/extend',
    ]);
    final extendData = adapter.requests.last.data as Map;
    expect(extendData['dueOn'], '2026-12-30');
    expect(extendData['note'], '补充材料');
  });

  test('申请材料：上传 base64、删除 DELETE', () async {
    adapter = _FakeAdapter((options, _) async {
      if (options.method == 'POST') {
        return _json({
          'id': 'f2',
          'name': 'proof.png',
          'size': 3,
          'mime': 'image/png',
          'url': 'api/portal/applications/app-1/files/f2',
        }, 201);
      }
      return _json({'ok': true}, 200);
    });
    service.debugAttachAdapter(adapter);
    final up = await service.uploadApplicationFile('app-1', name: 'proof.png', bytes: [1, 2, 3]);
    expect(up.ok, isTrue);
    expect(up.data!.id, 'f2');
    final req = adapter.requests[0];
    expect(req.method, 'POST');
    expect(req.uri.path, '/approval/api/portal/applications/app-1/files');
    expect((req.data as Map)['name'], 'proof.png');
    expect((req.data as Map)['contentBase64'], base64Encode([1, 2, 3]));

    final del = await service.deleteApplicationFile('app-1', 'f2');
    expect(del.ok, isTrue);
    expect(adapter.requests[1].method, 'DELETE');
    expect(adapter.requests[1].uri.path, '/approval/api/portal/applications/app-1/files/f2');
  });

  test('events：列表、创建、更新、详情解析', () async {
    adapter = _FakeAdapter((options, _) async {
      if (options.method == 'GET') {
        if (options.uri.path.endsWith('/events')) {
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
          }, 200);
        }
        return _json({
          'id': 'e1',
          'name': '秋季大修',
          'type': 'repair',
          'department': '维修部',
          'starts_on': '2026-12-10',
          'ends_on': '2026-12-12',
          'files': <dynamic>[],
          'applications': {
            'items': [_appJson(status: 'DRAFT')],
            'total': 1,
            'page': 1,
            'pageSize': 50,
          },
          'counts': {'DRAFT': 1},
        }, 200);
      }
      return _json({
        'id': 'e1',
        'name': '秋季大修',
        'type': 'repair',
        'department': '维修部',
        'starts_on': '2026-12-10',
        'ends_on': '2026-12-12',
      }, options.method == 'POST' ? 201 : 200);
    });
    service.debugAttachAdapter(adapter);
    final list = await service.events();
    expect(list.ok, isTrue);
    expect(list.data!.items.single.typeLabel, '大修');
    expect(list.data!.items.single.count, 3);
    expect(list.data!.items.single.approved, 1);

    final detail = await service.event('e1');
    expect(detail.ok, isTrue);
    expect(detail.data!.applications.items.single.status, VolunteerApplicationStatus.draft);
    expect(detail.data!.counts['DRAFT'], 1);

    final created = await service.createEvent(
      name: '秋季大修',
      type: 'repair',
      department: '维修部',
      startsOn: '2026-12-10',
      endsOn: '2026-12-12',
    );
    expect(created.ok, isTrue);
    expect(adapter.requests.last.method, 'POST');
    expect((adapter.requests.last.data as Map)['startsOn'], '2026-12-10');

    final updated = await service.updateEvent('e1', name: '秋季大修', startsOn: '2026-12-10', endsOn: '2026-12-13');
    expect(updated.ok, isTrue);
    expect(adapter.requests.last.method, 'PATCH');
    expect((adapter.requests.last.data as Map)['endsOn'], '2026-12-13');
  });

  test('活动名单：添加行、提交、初审通过/退回、材料上传删除', () async {
    adapter = _FakeAdapter((options, _) async {
      if (options.uri.path.endsWith('/rows')) {
        return _json({'items': [_appJson(status: 'DRAFT')]}, 201);
      }
      if (options.uri.path.endsWith('/submit')) {
        return _json({'results': [{'id': 'app-1', 'ok': true, 'status': 'REVIEW'}]}, 200);
      }
      if (options.uri.path.endsWith('/reviews')) {
        return _json({'results': [{'id': 'app-1', 'ok': false, 'error': '不能审核本人填报'}]}, 200);
      }
      if (options.uri.path.endsWith('/files')) {
        return _json({'id': 'ef1', 'name': 'a.jpg', 'size': 2, 'mime': 'image/jpeg', 'url': 'u'}, 201);
      }
      return _json({'ok': true}, 200);
    });
    service.debugAttachAdapter(adapter);
    final row = await service.addEventRow('e1', {
      'studentNo': '20260001',
      'metrics': {'identity': 'audience', 'position': 'basic'},
    });
    expect(row.ok, isTrue);
    expect(row.data!.single.id, 'app-1');
    expect(adapter.requests[0].uri.path, '/approval/api/portal/events/e1/rows');

    final submitted = await service.submitEventRows('e1', ['app-1']);
    expect(submitted.ok, isTrue);
    expect(submitted.data!.single.status, 'REVIEW');
    expect((adapter.requests[1].data as Map)['ids'], ['app-1']);

    final reviewed = await service.reviewEventRows('e1', ['app-1'], action: 'approve', note: '同意');
    expect(reviewed.ok, isTrue);
    expect(reviewed.data!.single.ok, isFalse);
    expect(reviewed.data!.single.error, '不能审核本人填报');
    final reviewData = adapter.requests[2].data as Map;
    expect(reviewData['action'], 'approve');
    expect(reviewData['note'], '同意');

    final up = await service.uploadEventFile('e1', name: 'a.jpg', bytes: [9, 8]);
    expect(up.ok, isTrue);
    expect(adapter.requests[3].uri.path, '/approval/api/portal/events/e1/files');
    final del = await service.deleteEventFile('e1', 'ef1');
    expect(del.ok, isTrue);
    expect(adapter.requests[4].method, 'DELETE');
    expect(adapter.requests[4].uri.path, '/approval/api/portal/events/e1/files/ef1');
  });

  test('写请求 401：续期后用新令牌重放原请求（保留方法体）', () async {
    token = 'tok-old';
    refreshResult = true;
    onRefresh = () => token = 'tok-new';
    adapter = _FakeAdapter((options, attempt) async {
      if (attempt == 1) return _json({'error': '过期', 'code': 'invalid_token'}, 401);
      return _json(_appJson(status: 'WAITING', canEdit: false), 200);
    });
    service.debugAttachAdapter(adapter);
    final res = await service.submitApplication('app-1');
    expect(res.ok, isTrue);
    expect(refreshCalls, 1);
    expect(adapter.requests, hasLength(2));
    expect(adapter.requests[0].headers['Authorization'], 'Bearer tok-old');
    expect(adapter.requests[1].headers['Authorization'], 'Bearer tok-new');
    expect(adapter.requests[1].method, 'POST');
    expect(adapter.requests[1].uri.path, '/approval/api/portal/applications/app-1/submit');
  });

  test('写请求业务错误保留服务端文案与错误码（unbound / 409）', () async {
    adapter = _FakeAdapter((options, _) async {
      if (options.method == 'POST') {
        return _json({'error': '该飞扬账号尚未绑定志愿积分门户账号', 'code': 'unbound'}, 403);
      }
      return _json({'error': '只有草稿可以修改'}, 409);
    });
    service.debugAttachAdapter(adapter);
    final res = await service.createApplication({'activity': 'x'});
    expect(res.status, VolunteerStatus.unbound);
    expect(res.message, '该飞扬账号尚未绑定志愿积分门户账号');
    final upd = await service.updateApplication('app-1', {});
    expect(upd.status, VolunteerStatus.error);
    expect(upd.message, '只有草稿可以修改');
  });
}
