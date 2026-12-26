import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:foc_app/core/constants/api_constants.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/services/fy_qr_login_service.dart';
import 'package:foc_app/services/oidc_service.dart';
import 'package:foc_app/views/auth/fy_qr_login_panel.dart';

const _sid = 'a3f1c2d4e5b6978899aabbccddeeff00112233445566778899aabbccddeeff00';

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
  headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
);

Dio _dioWith(_FakeAdapter adapter) {
  final dio = Dio(
    BaseOptions(
      validateStatus: (_) => true,
      headers: {'Content-Type': 'application/json'},
    ),
  );
  dio.httpClientAdapter = adapter;
  return dio;
}

class _FakeQrService extends FyQrLoginService {
  _FakeQrService({this.session, this.results = const []});

  FyQrSession? session;
  List<FyQrPollResult> results;
  int createCalls = 0;
  int pollCalls = 0;

  @override
  Future<FyQrSession?> createSession({required String platform}) async {
    createCalls++;
    return session;
  }

  @override
  Future<FyQrPollResult> poll(FyQrSession session) async {
    pollCalls++;
    if (results.isEmpty) return const FyQrPollResult(FyQrPollStatus.pending);
    final index = pollCalls - 1 < results.length
        ? pollCalls - 1
        : results.length - 1;
    return results[index];
  }
}

void main() {
  tearDown(() {
    OidcService.debugAttachAdapter(Dio().httpClientAdapter);
  });

  group('FyQrLoginService', () {
    test('创建会话：POST qr/create 并解析 session/poll_token', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({
          'success': true,
          'session_id': _sid,
          'poll_token': 'pt',
          'expires_in': 120,
        }, 200),
      );
      final service = FyQrLoginService(dio: _dioWith(adapter));

      final session = await service.createSession(platform: 'Android 手机');
      expect(session, isNotNull);
      expect(session!.sessionId, _sid);
      expect(session.pollToken, 'pt');
      expect(session.expiresIn, const Duration(seconds: 120));
      expect(session.qrPayload, '[fylogin];$_sid');
      expect(
        adapter.requests.single.uri.toString(),
        ApiConstants.fyAuthQrCreateUrl,
      );
      expect(adapter.requests.single.data, {'platform': 'Android 手机'});
    });

    test('创建会话被限流时给出可展示文案', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({'success': false, 'status': 'rate_limited'}, 429),
      );
      final service = FyQrLoginService(dio: _dioWith(adapter));
      final session = await service.createSession(platform: 'Web 登录页');
      expect(session, isNull);
      expect(service.lastError, '操作过于频繁，请稍后再试');
    });

    test('轮询状态映射：pending/confirmed/cancelled/expired/consumed', () async {
      Future<FyQrPollStatus> map(String status) async {
        final adapter = _FakeAdapter(
          (_) async => _json({'success': true, 'status': status}, 200),
        );
        final service = FyQrLoginService(dio: _dioWith(adapter));
        final res = await service.poll(
          const FyQrSession(
            sessionId: _sid,
            pollToken: 'pt',
            expiresIn: Duration(seconds: 120),
          ),
        );
        return res.status;
      }

      expect(await map('pending'), FyQrPollStatus.pending);
      expect(await map('confirmed'), FyQrPollStatus.confirmed);
      expect(await map('cancelled'), FyQrPollStatus.cancelled);
      expect(await map('expired'), FyQrPollStatus.expired);
      expect(await map('consumed'), FyQrPollStatus.consumed);
    });

    test('轮询 session_not_found 视为已过期', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({'success': false, 'status': 'session_not_found'}, 400),
      );
      final service = FyQrLoginService(dio: _dioWith(adapter));
      final res = await service.poll(
        const FyQrSession(
          sessionId: _sid,
          pollToken: 'pt',
          expiresIn: Duration(seconds: 120),
        ),
      );
      expect(res.status, FyQrPollStatus.expired);
    });

    test('扫码确认走 IdP qr/confirm 并带 Bearer', () async {
      final adapter = _FakeAdapter((options) async {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data as String) as Map;
        if (body['mode'] == 'scan') {
          return _json({
            'success': true,
            'requester_platform': 'Web 登录页',
            'requester_ip': '1.2.*.*',
          }, 200);
        }
        if (body['mode'] == 'confirm') {
          return _json({'success': true, 'status': 'confirmed'}, 200);
        }
        return _json({'success': true, 'status': 'cancelled'}, 200);
      });
      final service = FyQrLoginService(
        dio: _dioWith(adapter),
        tokenProvider: () => 'jwt.tok',
      );

      final requester = await service.scan(_sid);
      expect(requester?.platform, 'Web 登录页');
      expect(requester?.maskedIp, '1.2.*.*');
      expect(await service.confirm(_sid), isNull);
      await service.cancel(_sid);

      expect(adapter.requests.length, 3);
      for (final req in adapter.requests) {
        expect(req.uri.toString(), ApiConstants.fyAuthQrConfirmUrl);
        expect(req.headers['Authorization'], 'Bearer jwt.tok');
      }
      expect(
        adapter.requests[1].data,
        {'session_id': _sid, 'mode': 'confirm'},
      );
    });

    test('扫码确认 401 先续期再重试一次', () async {
      var token = 'old.jwt';
      var refreshCalls = 0;
      final adapter = _FakeAdapter((options) async {
        if (options.headers['Authorization'] == 'Bearer old.jwt') {
          return _json({'success': false, 'status': 'unauthorized'}, 401);
        }
        return _json({'success': true, 'status': 'confirmed'}, 200);
      });
      final service = FyQrLoginService(
        dio: _dioWith(adapter),
        tokenProvider: () => token,
        refresher: () async {
          refreshCalls++;
          token = 'new.jwt';
          return true;
        },
      );

      expect(await service.confirm(_sid), isNull);
      expect(refreshCalls, 1);
      expect(adapter.requests.length, 2);
      expect(adapter.requests[1].headers['Authorization'], 'Bearer new.jwt');
    });

    test('确认失败状态映射为友好文案', () async {
      Future<String?> errFor(String status, int code) async {
        final adapter = _FakeAdapter(
          (_) async => _json({'success': false, 'status': status}, code),
        );
        final service = FyQrLoginService(
          dio: _dioWith(adapter),
          tokenProvider: () => 'jwt.tok',
        );
        return service.confirm(_sid);
      }

      expect(await errFor('session_expired', 400), '登录码已过期，请在待登录设备上刷新二维码');
      expect(await errFor('session_cancelled', 400), '该登录请求已被拒绝');
      expect(await errFor('session_used', 409), '该登录码已被使用');
      expect(await errFor('unauthorized', 401), '登录状态已失效，请重新登录后再试');
      expect(await errFor('account_unavailable', 400), '当前账号不可授权其他设备登录');
    });
  });

  group('OidcService.exchangeQr', () {
    test('fy_qr 凭 poll_token 换同一套令牌对', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({
          'access_token': 'jwt.access',
          'refresh_token': 'refresh.hex',
          'expires_in': 900,
          'id_token': 'jwt.id',
        }, 200),
      );
      OidcService.debugAttachAdapter(adapter);

      final pair = await OidcService.exchangeQr(pollToken: 'pt');
      expect(pair.accessToken, 'jwt.access');
      expect(pair.refreshToken, 'refresh.hex');
      final req = adapter.requests.single;
      expect(req.uri.toString(), ApiConstants.fyAuthTokenUrl);
      expect(req.data, contains('grant_type=fy_qr'));
      expect(req.data, contains('client_id=focapp_native'));
      expect(req.data, contains('poll_token=pt'));
      expect(req.data, contains('scope=openid%20profile%20fy_role'));
    });

    test('会话不可消费时给二维码专用文案', () async {
      OidcService.debugAttachAdapter(
        _FakeAdapter(
          (_) async => _json({'error': 'invalid_grant'}, 400),
        ),
      );
      await expectLater(
        OidcService.exchangeQr(pollToken: 'pt'),
        throwsA(
          isA<OidcException>().having(
            (e) => e.message,
            'message',
            '二维码登录已过期，请刷新重试',
          ),
        ),
      );
    });
  });

  group('FyQrLoginPanel', () {
    testWidgets('过期后点击遮罩重新出码', (tester) async {
      final service = _FakeQrService(
        session: const FyQrSession(
          sessionId: _sid,
          pollToken: 'pt',
          expiresIn: Duration(seconds: 120),
        ),
        results: const [FyQrPollResult(FyQrPollStatus.expired)],
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: MaterialApp(
            home: Scaffold(
              body: FyQrLoginPanel(
                service: service,
                pollInterval: const Duration(milliseconds: 100),
                onLoggedIn: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();

      expect(service.createCalls, 1);
      expect(find.text('二维码已过期'), findsOneWidget);

      await tester.tap(find.text('二维码已过期'));
      await tester.pump();
      await tester.pump();
      expect(service.createCalls, 2);
      expect(find.text('二维码已过期'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
