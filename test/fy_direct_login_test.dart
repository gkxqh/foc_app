import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:foc_app/core/constants/api_constants.dart';
import 'package:foc_app/services/oidc_service.dart';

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

const _tokenPair = {
  'access_token': 'jwt.access',
  'refresh_token': 'refresh.hex',
  'expires_in': 900,
  'id_token': 'jwt.id',
};

void main() {
  tearDown(() {
    OidcService.refreshOverride = null;
    OidcService.debugAttachAdapter(Dio().httpClientAdapter);
  });

  group('OidcService App 内直连登录', () {
    test('发送短信验证码走 IdP sms/send', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({'success': true, 'status': 'code_sent'}, 200),
      );
      OidcService.debugAttachAdapter(adapter);

      await OidcService.sendSmsCode(' 15923324787 ');
      expect(adapter.requests.single.uri.toString(), ApiConstants.fyAuthSmsSendUrl);
      expect(adapter.requests.single.data, {'phone': '15923324787'});
    });

    test('发送邮箱验证码走 IdP email/send', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({'success': true, 'status': 'code_sent'}, 200),
      );
      OidcService.debugAttachAdapter(adapter);

      await OidcService.sendEmailCode(' test@example.com ');
      expect(adapter.requests.single.uri.toString(), ApiConstants.fyAuthEmailSendUrl);
      expect(adapter.requests.single.data, {'email': 'test@example.com'});
    });

    test('发码频控返回友好文案', () async {
      OidcService.debugAttachAdapter(
        _FakeAdapter((_) async => _json({'success': false, 'status': 'too_frequent'}, 200)),
      );
      await expectLater(
        OidcService.sendSmsCode('15923324787'),
        throwsA(isA<OidcException>().having(
          (e) => e.message,
          'message',
          '验证码发送过于频繁，请稍后再试',
        )),
      );
    });

    test('fy_sms 直连签发令牌对', () async {
      final adapter = _FakeAdapter((_) async => _json(_tokenPair, 200));
      OidcService.debugAttachAdapter(adapter);

      final pair = await OidcService.exchangeSms(
        phone: '15923324787',
        code: '123456',
      );
      expect(pair.accessToken, 'jwt.access');
      expect(pair.refreshToken, 'refresh.hex');
      final req = adapter.requests.single;
      expect(req.uri.toString(), ApiConstants.fyAuthTokenUrl);
      expect(req.data, contains('grant_type=fy_sms'));
      expect(req.data, contains('client_id=focapp_native'));
      expect(req.data, contains('phone=15923324787'));
      expect(req.data, contains('code=123456'));
    });

    test('fy_email 直连签发令牌对', () async {
      final adapter = _FakeAdapter((_) async => _json(_tokenPair, 200));
      OidcService.debugAttachAdapter(adapter);

      final pair = await OidcService.exchangeEmail(
        email: 'test@example.com',
        code: '654321',
      );
      expect(pair.accessToken, 'jwt.access');
      expect(adapter.requests.single.data, contains('grant_type=fy_email'));
      expect(adapter.requests.single.data, contains('email=test%40example.com'));
    });

    test('验证码错误、未注册、限流分别映射文案', () async {
      Future<void> expectError(String error, int status, String msg) async {
        OidcService.debugAttachAdapter(
          _FakeAdapter((_) async => _json({'error': error}, status)),
        );
        await expectLater(
          OidcService.exchangeSms(phone: '15923324787', code: '000000'),
          throwsA(isA<OidcException>().having((e) => e.message, 'message', msg)),
        );
      }

      await expectError('invalid_grant', 400, '验证码错误或已过期，请重新获取');
      await expectError('unregistered', 400, '该账号尚未注册飞扬统一身份，请先注册');
      await expectError('slow_down', 429, '尝试过于频繁，请稍后再试');
    });

    test('refresh_token 被拒仍保留过期文案', () async {
      OidcService.debugAttachAdapter(
        _FakeAdapter((_) async => _json({'error': 'invalid_grant'}, 400)),
      );
      await expectLater(
        OidcService.refresh('old.refresh'),
        throwsA(isA<OidcException>().having(
          (e) => e.message,
          'message',
          '登录状态已过期，请重新登录',
        )),
      );
    });
  });
}
