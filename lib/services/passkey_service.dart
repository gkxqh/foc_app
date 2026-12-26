import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:passkeys/authenticator.dart';
import 'package:passkeys/exceptions.dart' as pk;
import 'package:passkeys_platform_interface/passkeys_platform_interface.dart';
import 'package:passkeys_platform_interface/types/types.dart';

import 'account_center_service.dart';
import 'oidc_service.dart';

/// 应用内原生通行密钥（Android Credential Manager）编排。
///
/// 流程与网页端同构（RP ID = feiyang.ac.cn，凭据互通）：
/// - 注册：passkey/register_options（需 Bearer JWT，401 由 AccountCenterService
///   自动续期重试）→ Credential Manager create → passkey/register_verify
/// - 登录：passkey/login_options（匿名挑战）→ Credential Manager authenticate
///   → token 端点 grant_type=fy_passkey 直接换 FyAuthTokenPair（服务端与
///   fy_sms/fy_qr 同构的自定义 grant）
///
/// 服务端 options 响应即 W3C JSON 序列化（{options:{publicKey:{...}}}），
/// 插件 RegisterRequestType/AuthenticateRequestType 的 fromJson 原生兼容。
class PasskeyService {
  PasskeyService._();
  static final PasskeyService instance = PasskeyService._();

  final PasskeyAuthenticator _authenticator = PasskeyAuthenticator();
  final AccountCenterService _account = AccountCenterService.instance;

  /// 仅测试使用：替换 Credential Manager 封装，避免测试触发系统验证面板。
  @visibleForTesting
  static PasskeyAuthenticator? authenticatorOverride;

  PasskeyAuthenticator get _auth => authenticatorOverride ?? _authenticator;

  /// Web 端（浏览器 WebAuthn，经 `web/passkeys_bridge.js` 桥接）与 Android
  /// 原生端（Credential Manager）启用；iOS/桌面原生继续走浏览器 OIDC 通道
  /// （iOS 待 assetlinks 的 AASA 侧配套后另行接入）。
  bool get isSupportedOnDevice => kIsWeb || (!kIsWeb && Platform.isAndroid);

  /// 设备/浏览器侧可用性（凭据提供方 + 用户验证就绪）。
  /// 不可用时调用方回退其他登录方式并提示原因。
  Future<bool> isAvailable() async {
    if (!isSupportedOnDevice) return false;
    try {
      final av = await PasskeysPlatform.instance.getAvailability();
      return isAvailabilityUsable(av, web: kIsWeb);
    } catch (_) {
      return false;
    }
  }

  /// 可用性判定：Web 端浏览器支持 WebAuthn 即显示（无平台验证器时仍可
  /// 跨设备/Hybrid 认证）；Android 端要求提供方支持且用户验证就绪。
  static bool isAvailabilityUsable(AvailabilityType av, {required bool web}) {
    if (web) {
      return av is AvailabilityTypeWeb && av.hasPasskeySupport;
    }
    return av is AvailabilityTypeAndroid &&
        av.hasPasskeySupport &&
        (av.isUserVerifyingPlatformAuthenticatorAvailable ?? true);
  }

  /// 在当前登录账号名下注册一把新通行密钥。成功返回 passkey_id。
  Future<String> register({required String name}) async {
    final optionsRes = await _account.passkeyRegisterOptions();
    if (optionsRes['success'] != true) {
      final status = optionsRes['status']?.toString() ?? '';
      throw PasskeyFlowException(_registerOptionsError(status));
    }
    final publicKey = _publicKeyOf(optionsRes);

    final RegisterResponseType attestation;
    try {
      attestation = await _auth.register(
        RegisterRequestType.fromJson(publicKey),
      );
    } on pk.PasskeyAuthCancelledException {
      throw PasskeyCancelledException();
    } on pk.AuthenticatorException catch (e) {
      throw PasskeyFlowException('通行密钥创建失败：${e.runtimeType}');
    }

    final res = await _account.passkeyRegisterVerify(
      name: name,
      credential: {
        'id': attestation.id,
        'credentialId': attestation.rawId,
        'rawId': attestation.rawId,
        'clientDataJSON': attestation.clientDataJSON,
        'attestationObject': attestation.attestationObject,
      },
    );
    if (res['success'] != true) {
      throw PasskeyFlowException(_registerVerifyError(res));
    }
    return (res['passkey_id'] ?? '').toString();
  }

  /// 免密登录：本机通行密钥断言直接换令牌对。异常语义与 OidcService.login 对齐。
  static Future<FyAuthTokenPair> Function()? loginOverride; // 测试注入

  Future<FyAuthTokenPair> login() async {
    final override = loginOverride;
    if (override != null) return override();

    final optionsRes = await _account.passkeyLoginOptions();
    if (optionsRes['success'] != true) {
      final status = optionsRes['status']?.toString() ?? '';
      throw OidcException(
        status == 'rate_limited' ? '尝试过于频繁，请稍后再试' : '获取登录挑战失败，请重试',
        kind: status == 'rate_limited'
            ? OidcErrorKind.rejected
            : OidcErrorKind.unavailable,
      );
    }
    final Map<String, dynamic> publicKey;
    try {
      publicKey = _publicKeyOf(optionsRes);
    } on PasskeyFlowException catch (e) {
      // 登录链路统一走 OidcException（与会话/网络异常同型）；注册链路保留业务异常
      throw OidcException(e.message, kind: OidcErrorKind.unavailable);
    }

    final AuthenticateResponseType assertion;
    try {
      assertion = await _auth.authenticate(
        AuthenticateRequestType.fromJson(publicKey),
      );
    } on pk.PasskeyAuthCancelledException {
      throw OidcException('已取消登录', kind: OidcErrorKind.rejected);
    } on pk.AuthenticatorException catch (e) {
      throw OidcException(
        '通行密钥验证失败：${e.runtimeType}',
        kind: OidcErrorKind.rejected,
      );
    }

    return OidcService.exchangePasskey(credential: {
      'id': assertion.id,
      'credentialId': assertion.rawId,
      'rawId': assertion.rawId,
      'clientDataJSON': assertion.clientDataJSON,
      'authenticatorData': assertion.authenticatorData,
      'signature': assertion.signature,
    });
  }

  // ─────────────── 内部 ───────────────

  /// options 响应约定为 {options:{publicKey:{...}}}；缺失即视为服务端异常
  static Map<String, dynamic> _publicKeyOf(Map<String, dynamic> res) {
    final options = res['options'];
    final publicKey = options is Map ? options['publicKey'] : null;
    if (publicKey is! Map<String, dynamic>) {
      throw PasskeyFlowException('服务端挑战格式异常，请重试');
    }
    return publicKey;
  }

  static String _registerOptionsError(String status) {
    if (status == 'unauthorized') return '登录状态已过期，请重新登录后再绑定';
    if (status == 'rate_limited') return '尝试过于频繁，请稍后再试';
    return '获取注册挑战失败，请重试';
  }

  static String _registerVerifyError(Map<String, dynamic> res) {
    return switch (res['status']?.toString()) {
      'challenge_invalid' => '验证已过期，请重试',
      'credential_taken' => '这把通行密钥已被其他账号绑定',
      'attestation_failed' => '通行密钥校验未通过，请重试',
      'unauthorized' => '登录状态已过期，请重新登录后再绑定',
      _ => res['message']?.toString().isNotEmpty == true
          ? res['message'].toString()
          : '注册失败，请重试',
    };
  }
}

/// 注册流程业务失败（区别于用户取消）
class PasskeyFlowException implements Exception {
  PasskeyFlowException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 用户取消（调用方静默处理，不打断体验）
class PasskeyCancelledException implements Exception {}
