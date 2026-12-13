import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:passkeys/authenticator.dart';
import 'package:passkeys/exceptions.dart' as pk;
import 'package:passkeys_platform_interface/types/types.dart';

import 'package:foc_app/services/account_center_service.dart';
import 'package:foc_app/services/oidc_service.dart';
import 'package:foc_app/services/passkey_service.dart';

/// 可替换的假后端：按请求序号响应，并记录请求体/头，供断言路由契约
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

/// 与服务端 {options:{publicKey:{...}}} 同形的最小登录挑战（W3C JSON 序列化）
const _loginOptions = {
  'success': true,
  'options': {
    'publicKey': {
      'challenge': 'Y2hhbGxlbmdl',
      'rpId': 'feiyang.ac.cn',
      'timeout': 60000,
      'userVerification': 'required',
    },
  },
};

/// 与服务端 {options:{publicKey:{...}}} 同形的最小注册挑战
const _registerOptions = {
  'success': true,
  'options': {
    'publicKey': {
      'challenge': 'cmVnLWNoYWxsZW5nZQ',
      'rp': {'name': '飞扬账号', 'id': 'feiyang.ac.cn'},
      'user': {'id': 'MQ', 'name': 'tester', 'displayName': 'tester'},
      'pubKeyCredParams': [
        {'type': 'public-key', 'alg': -7},
      ],
      'timeout': 60000,
      'authenticatorSelection': {
        'requireResidentKey': true,
        'userVerification': 'required',
      },
      'excludeCredentials': <Map<String, dynamic>>[],
    },
  },
};

const _tokenPair = {
  'access_token': 'acc',
  'refresh_token': 'ref',
  'expires_in': 900,
  'id_token': 'idn',
  'token_type': 'Bearer',
  'scope': 'openid profile fy_role',
};

const _assertion = AuthenticateResponseType(
  id: 'cred-id',
  rawId: 'raw-cred-id',
  clientDataJSON: 'eyJjaGFsbGVuZ2UiOiJZMmhoYkN4bWNsZW1kbGUifQ',
  authenticatorData: 'YXV0aERhdGE',
  signature: 'c2ln',
  userHandle: '',
);

const _attestation = RegisterResponseType(
  id: 'new-cred',
  rawId: 'raw-new-cred',
  clientDataJSON: 'e30',
  attestationObject: 'YXR0',
  transports: ['internal'],
);

/// 只覆写仪式、不触平台的假 authenticator（PasskeyService 仅调用这两个方法）
class _FakeAuthenticator extends PasskeyAuthenticator {
  _FakeAuthenticator({
    this.registerResult,
    this.authenticateResult,
    this.authenticateError,
  });

  final RegisterResponseType? registerResult;
  final AuthenticateResponseType? authenticateResult;
  final Object? authenticateError;

  @override
  Future<RegisterResponseType> register(RegisterRequestType request) async {
    return registerResult!;
  }

  @override
  Future<AuthenticateResponseType> authenticate(
    AuthenticateRequestType request,
  ) async {
    final e = authenticateError;
    if (e != null) throw e;
    return authenticateResult!;
  }
}

void main() {
  setUp(() {
    PasskeyService.authenticatorOverride = null;
    OidcService.refreshOverride = null;
    _currentToken = null;
  });

  tearDown(() {
    PasskeyService.authenticatorOverride = null;
    OidcService.refreshOverride = null;
    _currentToken = null;
  });

  group('OidcService.exchangePasskey', () {
    test('成功：fy_passkey grant 请求体正确，令牌对完整解析', () async {
      final adapter = _FakeAdapter((options, attempt) async {
        expect(options.uri.queryParameters['route'], 'token');
        expect(options.method, 'POST');
        return _json(_tokenPair, 200);
      });
      OidcService.debugAttachAdapter(adapter);

      final pair = await OidcService.exchangePasskey(credential: {
        'rawId': 'abc',
        'clientDataJSON': 'cda',
        'authenticatorData': 'ad',
        'signature': 'sig',
      });

      expect(pair.accessToken, 'acc');
      expect(pair.refreshToken, 'ref');
      expect(pair.expiresIn, 900);
      expect(pair.idToken, 'idn');

      final body = adapter.requests.single.data as Map<String, dynamic>;
      expect(body['grant_type'], 'fy_passkey');
      expect(body['client_id'], 'focapp_native');
      expect((body['credential'] as Map)['rawId'], 'abc');
    });

    test('400 invalid_grant：按拒绝处理并映射友好文案', () async {
      OidcService.debugAttachAdapter(_FakeAdapter((_, _) async {
        return _json(
          {'error': 'invalid_grant', 'error_description': 'challenge_invalid'},
          400,
        );
      }));

      await expectLater(
        OidcService.exchangePasskey(credential: {'rawId': 'x'}),
        throwsA(
          isA<OidcException>()
              .having((e) => e.kind, 'kind', OidcErrorKind.rejected)
              .having((e) => e.message, 'message', '验证已过期，请重试'),
        ),
      );
    });

    test('凭据失效：credential_not_found 映射重新绑定提示', () async {
      OidcService.debugAttachAdapter(_FakeAdapter((_, _) async {
        return _json(
          {'error': 'invalid_grant', 'error_description': 'credential_not_found'},
          400,
        );
      }));

      await expectLater(
        OidcService.exchangePasskey(credential: {'rawId': 'x'}),
        throwsA(
          isA<OidcException>().having(
            (e) => e.message,
            'message',
            '这台设备上的通行密钥已失效，请重新绑定',
          ),
        ),
      );
    });

    test('5xx：按暂时不可用处理（不清会话）', () async {
      OidcService.debugAttachAdapter(_FakeAdapter((_, _) async {
        return _json({'error': 'server_error'}, 500);
      }));

      await expectLater(
        OidcService.exchangePasskey(credential: {'rawId': 'x'}),
        throwsA(
          isA<OidcException>().having(
            (e) => e.kind,
            'kind',
            OidcErrorKind.unavailable,
          ),
        ),
      );
    });
  });

  group('AccountCenterService 通行密钥端点', () {
    test('register_options：携带 Bearer；401 时续期并重试一次', () async {
      final adapter = _FakeAdapter((options, attempt) async {
        expect(options.uri.queryParameters['route'], 'passkey/register_options');
        if (attempt == 1) {
          expect(options.headers['Authorization'], 'Bearer stale');
          return _json({'success': false, 'status': 'unauthorized'}, 401);
        }
        expect(options.headers['Authorization'], 'Bearer fresh');
        return _json(_registerOptions, 200);
      });
      final service = AccountCenterService.instance;
      service.debugAttachAdapter(adapter);
      var refreshes = 0;
      _currentToken = 'stale';
      service.bind(
        token: () => _currentToken,
        refresh: () async {
          refreshes++;
          _currentToken = 'fresh';
          return true;
        },
      );

      final res = await service.passkeyRegisterOptions();
      expect(res['success'], true);
      expect(refreshes, 1);
      expect(adapter.requests, hasLength(2));
    });

    test('register_verify：请求体含 name 与 credential', () async {
      final adapter = _FakeAdapter((options, _) async {
        expect(options.uri.queryParameters['route'], 'passkey/register_verify');
        return _json(
          {'success': true, 'status': 'registered', 'passkey_id': '7'},
          200,
        );
      });
      final service = AccountCenterService.instance;
      service.debugAttachAdapter(adapter);
      _currentToken = 'fresh';
      service.bind(token: () => _currentToken, refresh: () async => false);

      final res = await service.passkeyRegisterVerify(
        name: '我的安卓设备',
        credential: {'rawId': 'abc', 'clientDataJSON': 'c'},
      );
      expect(res['passkey_id'], '7');
      final body = adapter.requests.single.data as Map<String, dynamic>;
      expect(body['name'], '我的安卓设备');
      expect((body['credential'] as Map)['rawId'], 'abc');
    });

    test('login_options：匿名可达，返回 options.publicKey', () async {
      final adapter = _FakeAdapter((options, _) async {
        expect(options.uri.queryParameters['route'], 'passkey/login_options');
        return _json(_loginOptions, 200);
      });
      final service = AccountCenterService.instance;
      service.debugAttachAdapter(adapter);
      service.bind(token: () => null, refresh: () async => false);

      final res = await service.passkeyLoginOptions();
      expect(res['options']['publicKey']['challenge'], 'Y2hhbGxlbmdl');
    });
  });

  group('PasskeyService.login 编排', () {
    test('挑战 → 本机断言 → fy_passkey 换令牌，credential 字段齐全', () async {
      final accountAdapter = _FakeAdapter((_, _) async => _json(_loginOptions, 200));
      final tokenAdapter = _FakeAdapter((options, _) async {
        expect(options.uri.queryParameters['route'], 'token');
        return _json(_tokenPair, 200);
      });
      AccountCenterService.instance.debugAttachAdapter(accountAdapter);
      OidcService.debugAttachAdapter(tokenAdapter);
      AccountCenterService.instance.bind(token: () => null, refresh: () async => false);
      PasskeyService.authenticatorOverride = _FakeAuthenticator(
        authenticateResult: _assertion,
      );

      final pair = await PasskeyService.instance.login();

      expect(pair.accessToken, 'acc');
      final body = tokenAdapter.requests.single.data as Map<String, dynamic>;
      final cred = body['credential'] as Map;
      expect(body['grant_type'], 'fy_passkey');
      expect(cred['credentialId'], 'raw-cred-id');
      expect(cred['rawId'], 'raw-cred-id');
      expect(cred['authenticatorData'], 'YXV0aERhdGE');
      expect(cred['signature'], 'c2ln');
    });

    test('挑战获取被限流：OidcException(rejected) 带频控文案', () async {
      AccountCenterService.instance.debugAttachAdapter(
        _FakeAdapter((_, _) async => _json({'success': false, 'status': 'rate_limited'}, 429)),
      );
      AccountCenterService.instance.bind(token: () => null, refresh: () async => false);

      await expectLater(
        PasskeyService.instance.login(),
        throwsA(
          isA<OidcException>()
              .having((e) => e.kind, 'kind', OidcErrorKind.rejected)
              .having((e) => e.message, 'message', '尝试过于频繁，请稍后再试'),
        ),
      );
    });

    test('options 响应缺 publicKey：结构异常文案', () async {
      AccountCenterService.instance.debugAttachAdapter(
        _FakeAdapter((_, _) async => _json({'success': true, 'options': {}}, 200)),
      );
      AccountCenterService.instance.bind(token: () => null, refresh: () async => false);

      await expectLater(
        PasskeyService.instance.login(),
        throwsA(
          isA<OidcException>().having(
            (e) => e.kind,
            'kind',
            OidcErrorKind.unavailable,
          ),
        ),
      );
    });

    test('用户取消本机验证：映射「已取消登录」（页面据此静默）', () async {
      AccountCenterService.instance.debugAttachAdapter(
        _FakeAdapter((_, _) async => _json(_loginOptions, 200)),
      );
      AccountCenterService.instance.bind(token: () => null, refresh: () async => false);
      PasskeyService.authenticatorOverride = _FakeAuthenticator(
        authenticateError: pk.PasskeyAuthCancelledException(),
      );

      await expectLater(
        PasskeyService.instance.login(),
        throwsA(
          isA<OidcException>()
              .having((e) => e.kind, 'kind', OidcErrorKind.rejected)
              .having((e) => e.message, 'message', '已取消登录'),
        ),
      );
    });
  });

  group('PasskeyService.register 编排', () {
    test('注册挑战 → 本机 attestation → register_verify 回传 passkey_id', () async {
      final accountAdapter = _FakeAdapter((options, _) async {
        final route = options.uri.queryParameters['route'];
        if (route == 'passkey/register_options') return _json(_registerOptions, 200);
        expect(route, 'passkey/register_verify');
        final body = options.data as Map<String, dynamic>;
        expect(body['name'], '我的安卓设备');
        final cred = body['credential'] as Map;
        expect(cred['id'], 'new-cred');
        expect(cred['credentialId'], 'raw-new-cred');
        expect(cred['attestationObject'], 'YXR0');
        return _json({'success': true, 'status': 'registered', 'passkey_id': '9'}, 200);
      });
      final service = AccountCenterService.instance;
      service.debugAttachAdapter(accountAdapter);
      _currentToken = 'fresh';
      service.bind(token: () => _currentToken, refresh: () async => false);
      PasskeyService.authenticatorOverride = _FakeAuthenticator(
        registerResult: _attestation,
      );

      final passkeyId = await PasskeyService.instance.register(name: '我的安卓设备');
      expect(passkeyId, '9');
      expect(accountAdapter.requests, hasLength(2));
    });

    test('register_verify 报 credential_taken：业务文案', () async {
      final accountAdapter = _FakeAdapter((options, _) async {
        final route = options.uri.queryParameters['route'];
        if (route == 'passkey/register_options') return _json(_registerOptions, 200);
        return _json({'success': false, 'status': 'credential_taken'}, 409);
      });
      final service = AccountCenterService.instance;
      service.debugAttachAdapter(accountAdapter);
      _currentToken = 'fresh';
      service.bind(token: () => _currentToken, refresh: () async => false);
      PasskeyService.authenticatorOverride = _FakeAuthenticator(
        registerResult: _attestation,
      );

      await expectLater(
        PasskeyService.instance.register(name: 'k'),
        throwsA(
          isA<PasskeyFlowException>().having(
            (e) => e.message,
            'message',
            '这把通行密钥已被其他账号绑定',
          ),
        ),
      );
    });
  });
}

/// bind 的 token 供应商可变占位（测试内动态改令牌模拟续期）
String? _currentToken;
