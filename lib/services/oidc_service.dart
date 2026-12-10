import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../core/constants/api_constants.dart';

/// 统一身份认证（account.feiyang.ac.cn）OIDC 客户端。
///
/// 流程：系统浏览器打开 authorize（四通道登录，未注册手机号自动建号）
/// → 深链 fyappauth://callback?code=… 带回授权码
/// → App 以公共客户端身份（无 secret，PKCE S256）向 token 端点换令牌。
/// 持有：15 分钟 JWT access + 30 天轮换 refresh（每次刷新旧 refresh 作废）。
///
/// 本服务自带独立 Dio（不带业务 Authorization 拦截器），与 ApiClient 保持单向依赖：
/// ApiClient → 本服务（用于静默刷新），本服务绝不 import ApiClient。
class OidcService {
  OidcService._();

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  /// 一次完整登录。成功返回令牌对；用户取消/失败抛 [OidcException]。
  static Future<FyAuthTokenPair> login() async {
    final verifier = _generateVerifier();
    final challenge = _s256(verifier);
    // state 防 CSRF：回调时必须原样带回
    final state = _randomString(32);

    final uri = Uri.parse(ApiConstants.fyAuthAuthorizeUrl).replace(queryParameters: {
      'client_id': ApiConstants.fyAuthClientId,
      'redirect_uri': ApiConstants.fyAuthRedirectUri,
      'response_type': 'code',
      'scope': ApiConstants.fyAuthScope,
      'state': state,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
    });

    final String callback;
    try {
      callback = await FlutterWebAuth2.authenticate(
        url: uri.toString(),
        callbackUrlScheme: ApiConstants.fyAuthCallbackScheme,
      );
    } on PlatformException catch (e) {
      throw OidcException(_friendlyAuthError(e));
    } catch (_) {
      throw OidcException('无法打开登录页面，请检查网络后重试');
    }

    final cb = Uri.parse(callback);
    if (cb.queryParameters['state'] != state) {
      throw OidcException('登录回调校验失败，请重试');
    }
    final error = cb.queryParameters['error'];
    if (error != null) {
      throw OidcException(_friendlyAuthorizeError(error));
    }
    final code = cb.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw OidcException('登录未完成，请重试');
    }

    return exchangeCode(code: code, verifier: verifier);
  }

  /// 授权码换令牌（PKCE verifier 由本服务生成后从未离开 App，仅 code 经过深链）。
  static Future<FyAuthTokenPair> exchangeCode({
    required String code,
    required String verifier,
  }) async {
    final res = await _tokenRequest({
      'grant_type': 'authorization_code',
      'client_id': ApiConstants.fyAuthClientId,
      'code': code,
      'redirect_uri': ApiConstants.fyAuthRedirectUri,
      'code_verifier': verifier,
    });
    return res;
  }

  /// 静默续期。注意 refresh 轮换：返回的 refresh_token 是新的，旧的立即作废。
  static Future<FyAuthTokenPair> refresh(String refreshToken) async {
    return _tokenRequest({
      'grant_type': 'refresh_token',
      'client_id': ApiConstants.fyAuthClientId,
      'refresh_token': refreshToken,
    });
  }

  /// 退出登录时吊销令牌家族（refresh 吊销 = 同客户端整族 access+refresh 作废）。
  /// 尽力而为：网络失败不阻断本地登出。
  static Future<void> revoke(String refreshToken) async {
    try {
      await _dio.post(
        ApiConstants.fyAuthRevokeUrl,
        data: {'token': refreshToken, 'client_id': ApiConstants.fyAuthClientId},
      );
    } catch (_) {}
  }

  // ─────────────────────────── 内部 ───────────────────────────

  static Future<FyAuthTokenPair> _tokenRequest(Map<String, dynamic> body) async {
    final Response res;
    try {
      res = await _dio.post(ApiConstants.fyAuthTokenUrl, data: body);
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      final err = e.response?.data is Map
          ? (e.response!.data['error']?.toString() ?? '')
          : '';
      if (code == 400 && err == 'invalid_grant') {
        throw OidcException('登录状态已过期，请重新登录');
      }
      throw OidcException('统一认证服务暂不可用，请稍后重试');
    }
    final data = res.data;
    if (res.statusCode != 200 || data is! Map || data['access_token'] == null) {
      throw OidcException('统一认证服务响应异常，请稍后重试');
    }
    return FyAuthTokenPair(
      accessToken: data['access_token'].toString(),
      refreshToken: data['refresh_token']?.toString() ?? '',
      expiresIn: (data['expires_in'] is int) ? data['expires_in'] as int : 0,
      idToken: data['id_token']?.toString(),
    );
  }

  /// code_verifier：48 随机字节的 base64url（64 字符，符合 RFC 7636 的 43-128 区间）
  static String _generateVerifier() =>
      base64UrlEncode(List<int>.generate(48, (_) => Random.secure().nextInt(256)))
          .replaceAll('=', '');

  static String _s256(String verifier) =>
      base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');

  static String _randomString(int length) {
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rnd = Random.secure();
    return List.generate(length, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  static String _friendlyAuthError(dynamic e) {
    // flutter_web_auth_2：用户关闭浏览器页/取消授权
    final code = e.code?.toString() ?? '';
    if (code == 'user_cancelled' || code.contains('cancel')) {
      return '已取消登录';
    }
    return '登录未完成，请重试';
  }

  static String _friendlyAuthorizeError(String error) {
    // authorize 端点错误码（见 fy_auth Authorize::errorRedirect）
    switch (error) {
      case 'unauthorized_client':
      case 'invalid_client':
        return '应用未获授权登录，请联系管理员';
      case 'access_denied':
        return '已取消登录';
      default:
        return '登录未完成（$error），请重试';
    }
  }
}

/// IdP 签发的令牌对（access 为 15 分钟 RS256 JWT；refresh 30 天、轮换式）
class FyAuthTokenPair {
  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final String? idToken;

  const FyAuthTokenPair({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.idToken,
  });
}

/// 统一认证流程的业务异常（message 已是可直接展示的中文文案）
class OidcException implements Exception {
  final String message;
  const OidcException(this.message);
  @override
  String toString() => message;
}
