import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/core/network/api_client.dart';
import 'package:foc_app/models/saved_account.dart';
import 'package:foc_app/models/user_model.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/services/oidc_service.dart';

/// 可替换的假后端：按请求序号决定响应，并记录每次请求携带的令牌
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions options, int attempt) respond;

  final List<String?> sentAuth = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sentAuth.add(options.headers['Authorization'] as String?);
    return await respond(options, sentAuth.length);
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

const _expired = {'message': 'expired'};

const _phoneA = '13800000001';
const _phoneB = '13800000002';

const _savedB = SavedAccount(
  phone: _phoneB,
  token: 'b-expired',
  refreshToken: 'rB',
  tokenKind: 'jwt',
  savedAt: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> refreshCalls;
  late int unauthorized;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiClient().init();
    await ApiClient().clearToken();
    unauthorized = 0;
    refreshCalls = [];
    ApiClient().onUnauthorized = () => unauthorized++;
    ApiClient().onSessionRotated = null;
    OidcService.refreshOverride = null;
  });

  tearDown(() {
    OidcService.refreshOverride = null;
    ApiClient().onUnauthorized = null;
    ApiClient().onSessionRotated = null;
  });

  /// 续期固定以某种性质失败
  void refreshFailsWith(OidcErrorKind kind) {
    OidcService.refreshOverride = (refresh) async {
      refreshCalls.add(refresh);
      throw OidcException('模拟续期失败', kind: kind);
    };
  }

  group('ApiClient 续期', () {
    test('续期暂时不可用：保留登录态，请求按网络异常返回，不触发登出', () async {
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      refreshFailsWith(OidcErrorKind.unavailable);
      ApiClient().debugUseAdapter(_FakeAdapter((_, _) => _json(_expired, 401)));

      final res = await ApiClient().get<Map<String, dynamic>>('/v1/user/getUserInfo');

      expect(res.success, isFalse);
      // 不能把原始 401 暴露给调用方——那会被各页面当成"登录已过期"
      expect(res.statusCode, isNot(401));
      expect(ApiClient().accessToken, 'a1');
      expect(ApiClient().refreshToken, 'r1');
      expect(ApiClient().isJwtToken, isTrue);
      expect(unauthorized, 0);
    });

    test('续期被 IdP 拒绝：并发 401 只续期一次，令牌清空并通知登出', () async {
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      refreshFailsWith(OidcErrorKind.rejected);
      ApiClient().debugUseAdapter(_FakeAdapter((_, _) => _json(_expired, 401)));

      final results = await Future.wait([
        ApiClient().get<Map<String, dynamic>>('/v1/user/getUserInfo'),
        ApiClient().get<Map<String, dynamic>>('/v1/status/getTicket'),
        ApiClient().get<Map<String, dynamic>>('/v1/status/getTicket'),
      ]);

      expect(refreshCalls, hasLength(1));
      expect(results.every((r) => r.statusCode == 401), isTrue);
      expect(ApiClient().accessToken, isNull);
      expect(ApiClient().refreshToken, isNull);
      expect(unauthorized, greaterThan(0));
    });

    test('请求发出后令牌已被别的请求续期：直接带新令牌重试，不再续期', () async {
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      final inFlight = Completer<void>();
      final gate = Completer<void>();
      final adapter = _FakeAdapter((_, attempt) async {
        if (attempt == 1) {
          // 这个请求已带着旧令牌 a1 发出；响应回来之前别处已经续期成 a2
          inFlight.complete();
          await gate.future;
          return _json(_expired, 401);
        }
        return _json({'success': true, 'data': {'ok': 1}}, 200);
      });
      ApiClient().debugUseAdapter(adapter);

      final pending = ApiClient().get<Map<String, dynamic>>('/v1/status/getTicket');
      await inFlight.future;
      await ApiClient().setAuthSession(accessToken: 'a2', refreshToken: 'r2');
      gate.complete();
      final res = await pending;

      expect(res.success, isTrue, reason: res.message);
      expect(adapter.sentAuth, ['Bearer a1', 'Bearer a2']);
      expect(refreshCalls, isEmpty);
    });

    test('续期成功后重试上传会重建表单', () async {
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      OidcService.refreshOverride = (refresh) async {
        refreshCalls.add(refresh);
        return const FyAuthTokenPair(accessToken: 'a2', refreshToken: 'r2', expiresIn: 900);
      };
      final adapter = _FakeAdapter(
        (_, attempt) => attempt == 1
            ? _json(_expired, 401)
            : _json({'success': true, 'rawdata': 'https://example/a.jpg'}, 200),
      );
      ApiClient().debugUseAdapter(adapter);

      final res = await ApiClient().uploadImage(
        XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'a.jpg'),
      );

      expect(res.success, isTrue, reason: res.message);
      expect(res.data, 'https://example/a.jpg');
      expect(adapter.sentAuth, ['Bearer a1', 'Bearer a2']);
      expect(ApiClient().refreshToken, 'r2');
    });

    test('legacy 令牌 401：不续期，直接清登录态', () async {
      await ApiClient().setToken('legacy-token');
      ApiClient().debugUseAdapter(_FakeAdapter((_, _) => _json(_expired, 401)));

      final res = await ApiClient().get<Map<String, dynamic>>('/v1/user/getUserInfo');

      expect(res.statusCode, 401);
      expect(ApiClient().accessToken, isNull);
      expect(unauthorized, 1);
      expect(refreshCalls, isEmpty);
    });
  });

  group('AuthProvider', () {
    test('并发 401 只登出一次、只提示一次', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setToken('legacy-token');
      var hints = 0;
      auth.onSessionExpiredHint = () => hints++;
      ApiClient().debugUseAdapter(_FakeAdapter((_, _) => _json(_expired, 401)));

      await Future.wait([
        auth.refreshUserInfo(),
        auth.refreshUserInfo(),
        auth.refreshUserInfo(),
      ]);
      // 登出是异步收尾的，等它跑完
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(auth.isLoggedIn, isFalse);
      expect(ApiClient().accessToken, isNull);
      expect(hints, 1);
    });

    test('续期成功后，本机保存的账号里的 refresh 跟着更新', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      await auth.upsertSavedAccount(
        const SavedAccount(
          phone: _phoneA,
          token: 'a1',
          refreshToken: 'r1',
          tokenKind: 'jwt',
          savedAt: 1,
        ),
      );
      OidcService.refreshOverride = (refresh) async {
        return const FyAuthTokenPair(accessToken: 'a2', refreshToken: 'r2', expiresIn: 900);
      };
      ApiClient().debugUseAdapter(
        _FakeAdapter(
          (_, attempt) => attempt == 1
              ? _json(_expired, 401)
              : _json({'success': true, 'data': {'phone': _phoneA}}, 200),
        ),
      );

      await ApiClient().get<Map<String, dynamic>>('/v1/user/getUserInfo');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final saved = await auth.loadSavedAccounts();
      expect(saved.single.refreshToken, 'r2');
      expect(saved.single.token, 'a2');
    });

    test('换绑手机号后，本机保存的账号改到新号名下并继续跟着续期', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setAuthSession(accessToken: 'a1', refreshToken: 'r1');
      await auth.upsertSavedAccount(
        const SavedAccount(
          phone: _phoneA,
          token: 'a0',
          refreshToken: 'r0',
          tokenKind: 'jwt',
          savedAt: 7,
        ),
      );
      const newPhone = '13900000009';
      ApiClient().debugUseAdapter(
        _FakeAdapter((options, _) => _json({'success': true, 'phone': newPhone}, 200)),
      );

      await auth.onPhoneChanged(_phoneA, newPhone);

      final saved = await auth.loadSavedAccounts();
      expect(auth.user?.phone, newPhone);
      expect(saved.single.phone, newPhone);
      expect(saved.single.savedAt, 7);
      expect(saved.single.token, 'a1');
      expect(saved.single.refreshToken, 'r1');

      // 之后续期：按新号匹配，保存的 refresh 不落旧
      OidcService.refreshOverride = (refresh) async {
        return const FyAuthTokenPair(accessToken: 'a2', refreshToken: 'r2', expiresIn: 900);
      };
      ApiClient().debugUseAdapter(
        _FakeAdapter((_, attempt) => attempt == 1 ? _json(_expired, 401) : _json({'success': true}, 200)),
      );
      await ApiClient().get<Map<String, dynamic>>('/v1/user/getUserInfo');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect((await auth.loadSavedAccounts()).single.refreshToken, 'r2');
    });

    test('切换保存的账号遇到网络异常：保留该账号，也不动当前登录态', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setToken('token-A');
      await auth.upsertSavedAccount(_savedB);
      refreshFailsWith(OidcErrorKind.unavailable);

      final err = await auth.switchToSavedAccount(_savedB);

      expect(err, contains('网络异常'));
      expect(ApiClient().accessToken, 'token-A');
      expect(auth.isLoggedIn, isTrue);
      expect((await auth.loadSavedAccounts()).map((a) => a.phone), contains(_phoneB));
    });

    test('切换保存的账号被 IdP 拒绝：移除该账号，当前登录态恢复', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setAuthSession(accessToken: 'aA', refreshToken: 'rA');
      await auth.upsertSavedAccount(_savedB);
      refreshFailsWith(OidcErrorKind.rejected);

      final err = await auth.switchToSavedAccount(_savedB);

      expect(err, contains('已过期'));
      expect(ApiClient().accessToken, 'aA');
      expect(ApiClient().refreshToken, 'rA');
      expect(auth.isLoggedIn, isTrue);
      expect(await auth.loadSavedAccounts(), isEmpty);
    });

    test('登出时通知大修：主账号会话结束的钩子被调用', () async {
      final auth = AuthProvider();
      auth.setUserForTest(UserModel(phone: _phoneA));
      await ApiClient().setToken('token-A');
      var called = 0;
      auth.onMainAccountChanged = () async => called++;

      await auth.logout();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(called, 1);
      expect(auth.isLoggedIn, isFalse);
    });
  });

  test('取消登录的错误码大小写不影响识别', () {
    expect(OidcService.debugFriendlyAuthError(PlatformException(code: 'CANCELED')), '已取消登录');
    expect(OidcService.debugFriendlyAuthError(PlatformException(code: 'user_cancelled')), '已取消登录');
    expect(
      OidcService.debugFriendlyAuthError(PlatformException(code: 'ESomethingElse', message: 'x')),
      startsWith('登录未完成'),
    );
  });
}
