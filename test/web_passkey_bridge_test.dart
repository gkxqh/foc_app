import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:passkeys_platform_interface/types/types.dart';

import 'package:foc_app/services/passkey_service.dart';

void main() {
  group('PasskeyService Web 可用性判定', () {
    test('Web 浏览器支持 WebAuthn 即可用（无平台验证器也可跨设备）', () {
      final av = AvailabilityTypeWeb(
        hasPasskeySupport: true,
        isNative: false,
        isUserVerifyingPlatformAuthenticatorAvailable: false,
        isConditionalMediationAvailable: null,
      );
      expect(PasskeyService.isAvailabilityUsable(av, web: true), isTrue);
    });

    test('Web 浏览器不支持 WebAuthn 时隐藏入口', () {
      final av = AvailabilityTypeWeb(
        hasPasskeySupport: false,
        isNative: false,
        isUserVerifyingPlatformAuthenticatorAvailable: null,
        isConditionalMediationAvailable: null,
      );
      expect(PasskeyService.isAvailabilityUsable(av, web: true), isFalse);
    });

    test('非 Web 端仍只接受 Android 且要求用户验证就绪', () {
      final androidOk = AvailabilityTypeAndroid(
        hasPasskeySupport: true,
        isNative: true,
        isUserVerifyingPlatformAuthenticatorAvailable: true,
      );
      final androidNoUv = AvailabilityTypeAndroid(
        hasPasskeySupport: true,
        isNative: true,
        isUserVerifyingPlatformAuthenticatorAvailable: false,
      );
      final web = AvailabilityTypeWeb(
        hasPasskeySupport: true,
        isNative: false,
        isUserVerifyingPlatformAuthenticatorAvailable: true,
        isConditionalMediationAvailable: true,
      );
      expect(PasskeyService.isAvailabilityUsable(androidOk, web: false), isTrue);
      expect(PasskeyService.isAvailabilityUsable(androidNoUv, web: false), isFalse);
      expect(PasskeyService.isAvailabilityUsable(web, web: false), isFalse);
    });
  });

  test('web/index.html 加载真实桥接脚本且桥接导出插件所需全局方法', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('<script src="passkeys_bridge.js"></script>'));
    expect(html, isNot(contains('passkeys unavailable on web')));
    final js = File('web/passkeys_bridge.js').readAsStringSync();
    for (final fn in [
      'exports.init = init',
      'exports.register = register',
      'exports.login = login',
      'exports.cancelCurrentAuthenticatorOperation = cancelCurrentAuthenticatorOperation',
      'exports.hasPasskeySupport = hasPasskeySupport',
      'exports.isUserVerifyingPlatformAuthenticatorAvailable = isUserVerifyingPlatformAuthenticatorAvailable',
      'exports.isConditionalMediationAvailable = isConditionalMediationAvailable',
    ]) {
      expect(js, contains(fn));
    }
  });
}
