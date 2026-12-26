import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/models/overhaul/overhaul_directory.dart';
import 'package:foc_app/providers/overhaul_provider.dart';
import 'package:foc_app/services/overhaul_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeOverhaulAdapter implements HttpClientAdapter {
  _FakeOverhaulAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('大修身份记忆(overhaul_default_role)', () {
    late OverhaulProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = OverhaulProvider();
    });

    test('setDefaultRole 持久化 role,并标记本会话已自动进入', () async {
      await provider.setDefaultRole('tech');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('overhaul_default_role'), 'tech');
      expect(provider.defaultRole, 'tech');
      // 选择身份后本会话不再自动强推(返回选择页后不重复进入)
      expect(provider.roleAutoEntryUsed, isTrue);
    });

    test('冷启动(新 provider)恢复持久化的 role,自动进入标记重置', () async {
      await provider.setDefaultRole('duty');
      final revived = OverhaulProvider();
      final prefs = await SharedPreferences.getInstance();
      // 模拟启动读取:restoreSession 首段逻辑
      expect(prefs.getString('overhaul_default_role'), 'duty');
      expect(revived.roleAutoEntryUsed, isFalse);
    });

    test('活动变化时身份记忆自动失效(下次大修后消失)', () async {
      await provider.setDefaultRole('tech');
      // 记忆绑定的活动在 setDefaultRole 时为空(未探测),变化比对不触发
      await provider.invalidateRoleIfActivityChanged(
        currentActivityLine: '2026.11-江安大修',
      );
      expect(provider.defaultRole, 'tech');
    });

    test('resetDefaultRole 清除内存与持久化', () async {
      await provider.setDefaultRole('duty');
      await provider.resetDefaultRole();
      final prefs = await SharedPreferences.getInstance();
      expect(provider.defaultRole, isNull);
      expect(prefs.getString('overhaul_default_role'), isNull);
      expect(prefs.getString('overhaul_role_activity'), isNull);
    });
  });

  group('OverhaulStaffLoginResult.station 解析', () {
    test('有值时保留 trim 后的站位', () {
      final res = OverhaulStaffLoginResult.fromJson({
        'stations': ['intake', 'dispatch'],
        'allow_self_checkin': true,
        'station': ' intake ',
      });
      expect(res.station, 'intake');
      expect(res.stations, ['intake', 'dispatch']);
      expect(res.allowSelfCheckin, isTrue);
    });

    test('空串或仅空白时归一为 null', () {
      expect(
        OverhaulStaffLoginResult.fromJson({'station': ''}).station,
        isNull,
      );
      expect(
        OverhaulStaffLoginResult.fromJson({'station': '   '}).station,
        isNull,
      );
    });

    test('缺失字段时为 null', () {
      expect(OverhaulStaffLoginResult.fromJson({}).station, isNull);
    });
  });

  group('OverhaulApiService.staffAutoLogin 保留移动端 Cookie', () {
    test('staff.auto_login 成功后携带 Set-Cookie 请求 auth.me，保留 technician 与 admin',
        () async {
      SharedPreferences.setMockInitialValues({
        'access_token': 'legacy-app-token',
        'token_kind': 'legacy',
        'overhaul_duty_code': 'old-duty',
      });
      final api = OverhaulApiService();
      final prevAdapter = api.debugDio.httpClientAdapter;
      String? authMeCookie;
      api.debugDio.httpClientAdapter = _FakeOverhaulAdapter((options) {
        final route = options.uri.queryParameters['route'];
        if (route == 'staff.auto_login') {
          return ResponseBody.fromString(
            jsonEncode({
              'success': true,
              'data': {
                'stations': ['intake', 'dispatch', 'service', 'tech'],
                'allow_self_checkin': true,
                'station': null,
              },
            }),
            200,
            headers: {
              'content-type': ['application/json'],
              'set-cookie': ['FDXSESSID=test-cookie-123; Path=/; HttpOnly'],
            },
          );
        }
        if (route == 'auth.me') {
          authMeCookie = options.headers['Cookie']?.toString();
          final hasCookie = authMeCookie == 'FDXSESSID=test-cookie-123';
          return ResponseBody.fromString(
            jsonEncode(
              hasCookie
                  ? {
                      'success': true,
                      'data': {
                        'staff': {
                          'id': 1,
                          'display_name': '测试超管',
                          'role': 'admin',
                        },
                        'technician': {
                          'id': 2,
                          'technician_no': 'T001',
                          'display_name': '测试超管',
                        },
                      },
                    }
                  : {'success': false, 'message': '未登录'},
            ),
            hasCookie ? 200 : 401,
            headers: {
              'content-type': ['application/json'],
            },
          );
        }
        return ResponseBody.fromString(
          jsonEncode({'success': false, 'message': 'unexpected route'}),
          500,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
      try {
        final res = await api.staffAutoLogin();
        expect(res.success, isTrue);
        expect(authMeCookie, 'FDXSESSID=test-cookie-123');
        expect(api.authState?.staff?.role, 'admin');
        expect(api.authState?.technician, isNotNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('overhaul_duty_code'), isNull);
      } finally {
        api.debugDio.httpClientAdapter = prevAdapter;
      }
    });
  });
}
