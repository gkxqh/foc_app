import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../core/constants/api_constants.dart';

/// 统一身份认证（account.feiyang.ac.cn）OIDC 客户端。
///
/// 流程：系统浏览器打开 authorize（四通道登录，未注册手机号自动建号）
/// → 授权码经回调带回（移动端：深链 fyappauth://callback；Web：同源 /auth.html
///   helper 页经 postMessage/localStorage 回传，回调地址随部署 origin 动态生成）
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

  /// 回调地址：移动端用登记的深链；Web 用「当前部署 origin + /auth.html」
  /// （helper 页随 build/web 一起发布；每个部署域名的完整 URI 都要在 IdP 逐字登记）
  static String get redirectUri =>
      kIsWeb ? '${Uri.base.origin}/auth.html' : ApiConstants.fyAuthRedirectUri;

  /// 一次完整登录。成功返回令牌对；用户取消/失败抛 [OidcException]。
  static Future<FyAuthTokenPair> login() async {
    final verifier = _generateVerifier();
    final challenge = _s256(verifier);
    // state 防 CSRF：回调时必须原样带回
    final state = _randomString(32);

    final uri = Uri.parse(ApiConstants.fyAuthAuthorizeUrl).replace(
      queryParameters: {
        // replace() 会整体覆盖 query——route=authorize 必须显式带上，
        // 否则 IdP 根路径分流会把已登录用户 302 到账号中心而非发码（本地 E2E 实证）
        'route': 'authorize',
        'client_id': ApiConstants.fyAuthClientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': ApiConstants.fyAuthScope,
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      },
    );

    final String callback;
    try {
      // Web 端用户手动关闭授权弹窗时，flutter_web_auth_2 可能永远不完成；
      // 超时兜底让登录页的 busy 态能恢复，用户可以重新发起登录。
      // 正常登录（通行密钥/扫码/邮箱/短信验证码）一般 3 分钟内足够。
      callback =
          await FlutterWebAuth2.authenticate(
            url: uri.toString(),
            callbackUrlScheme: ApiConstants.fyAuthCallbackScheme,
            options: kIsWeb
                ? const FlutterWebAuth2Options(
                    windowName: 'fyauth_login',
                    silentAuth: false,
                  )
                : const FlutterWebAuth2Options(),
          ).timeout(
            const Duration(minutes: 3),
            onTimeout: () => throw OidcException('登录等待超时，请重试'),
          );
    } on OidcException {
      // 超时等主动抛出的业务错误，保留原始文案。
      rethrow;
    } on PlatformException catch (e) {
      throw OidcException(_friendlyAuthError(e));
    } catch (e) {
      // 带上底层错误摘要：统一认证是新链路，静默吞错会让问题无从排查
      throw OidcException('无法打开登录页面（${_brief(e)}）');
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
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    });
    return res;
  }

  // ─────────────────────── App 内直连登录（不跳网页） ───────────────────────

  /// 发送 IdP 短信验证码（grant_type=fy_sms 的第一步）。
  static Future<void> sendSmsCode(String phone) =>
      _sendCode(ApiConstants.fyAuthSmsSendUrl, {'phone': phone.trim()});

  /// 发送 IdP 邮箱验证码（grant_type=fy_email 的第一步）。
  static Future<void> sendEmailCode(String email) =>
      _sendCode(ApiConstants.fyAuthEmailSendUrl, {'email': email.trim()});

  /// 手机号 + 验证码直连签发 IdP 令牌对（与浏览器授权码登录同一套 JWT/refresh）。
  static Future<FyAuthTokenPair> exchangeSms({
    required String phone,
    required String code,
  }) =>
      _tokenRequest({
        'grant_type': 'fy_sms',
        'client_id': ApiConstants.fyAuthClientId,
        'scope': ApiConstants.fyAuthScope,
        'phone': phone.trim(),
        'code': code.trim(),
      });

  /// 邮箱 + 验证码直连签发 IdP 令牌对。
  static Future<FyAuthTokenPair> exchangeEmail({
    required String email,
    required String code,
  }) =>
      _tokenRequest({
        'grant_type': 'fy_email',
        'client_id': ApiConstants.fyAuthClientId,
        'scope': ApiConstants.fyAuthScope,
        'email': email.trim(),
        'code': code.trim(),
      });

  /// 统一账号扫码登录：出码方持 poll_token 在扫码方确认后消费会话，
  /// 直接签发与授权码登录同一套 JWT + 轮换 refresh（与网页端 qr/verify 同语义）。
  static Future<FyAuthTokenPair> exchangeQr({required String pollToken}) =>
      _tokenRequest({
        'grant_type': 'fy_qr',
        'client_id': ApiConstants.fyAuthClientId,
        'scope': ApiConstants.fyAuthScope,
        'poll_token': pollToken.trim(),
      });

  static Future<void> _sendCode(
    String url,
    Map<String, dynamic> body,
  ) async {
    final Response res;
    try {
      res = await _dio.post(url, data: body);
    } on DioException catch (e) {
      throw OidcException('验证码发送失败（HTTP ${e.response?.statusCode ?? 0}）');
    }
    final data = res.data;
    if (res.statusCode != 200 || data is! Map) {
      throw OidcException('验证码发送失败（HTTP ${res.statusCode}）');
    }
    if (data['success'] == true) return;
    throw OidcException(_friendlySendCodeError(data['status']?.toString() ?? ''));
  }

  static String _friendlySendCodeError(String status) => switch (status) {
    'invalid_phone' => '请输入正确的11位手机号码',
    'invalid_email' => '请输入正确的邮箱地址',
    'too_frequent' => '验证码发送过于频繁，请稍后再试',
    'hourly_limit' => '发送次数已达上限，请稍后再试',
    'ip_hourly_limit' => '当前网络发送过于频繁，请稍后再试',
    'sms_failed' => '短信发送失败，请稍后重试',
    'mail_failed' => '邮件发送失败，请稍后重试',
    _ => '验证码发送失败（$status），请重试',
  };

  /// 仅测试使用：替换续期实现，避免测试访问真实 IdP。
  @visibleForTesting
  static Future<FyAuthTokenPair> Function(String refreshToken)? refreshOverride;

  /// 仅测试使用：注入假 HTTP 适配器（token 端点），避免测试访问真实网络。
  @visibleForTesting
  static void debugAttachAdapter(HttpClientAdapter adapter) {
    _dio.httpClientAdapter = adapter;
  }

  /// 静默续期。注意 refresh 轮换：返回的 refresh_token 是新的，旧的立即作废。
  static Future<FyAuthTokenPair> refresh(String refreshToken) async {
    final override = refreshOverride;
    if (override != null) return override(refreshToken);
    return _tokenRequest({
      'grant_type': 'refresh_token',
      'client_id': ApiConstants.fyAuthClientId,
      'refresh_token': refreshToken,
    });
  }

  /// 退出登录时吊销令牌家族（refresh 吊销 = 同客户端整族 access+refresh 作废）。
  /// 尽力而为：网络失败不阻断本地登出。form 编码免 CORS 预检（与 token 同口径）。
  static Future<void> revoke(String refreshToken) async {
    try {
      await _dio.post(
        ApiConstants.fyAuthRevokeUrl,
        data: {'token': refreshToken, 'client_id': ApiConstants.fyAuthClientId},
        options: Options(contentType: 'application/x-www-form-urlencoded'),
      );
    } catch (_) {}
  }

  /// 通行密钥直连换令牌（grant_type=fy_passkey）：断言出自 PasskeyService 的
  /// Credential Manager ceremony。credential 为嵌套结构走 JSON 体——原生端无
  /// CORS 预检问题；IdP token 端点 JSON/form 双格式兼容。
  static Future<FyAuthTokenPair> exchangePasskey({
    required Map<String, dynamic> credential,
  }) async {
    final Response res;
    try {
      res = await _dio.post(
        ApiConstants.fyAuthTokenUrl,
        data: <String, dynamic>{
          'grant_type': 'fy_passkey',
          'client_id': ApiConstants.fyAuthClientId,
          'credential': credential,
        },
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      final err = e.response?.data is Map
          ? (e.response!.data['error_description']?.toString() ??
                e.response!.data['error']?.toString() ??
                '')
          : '';
      // 400 = IdP 明确拒绝（挑战过期/断言无效/凭据失效），其余按「暂时不可用」处理
      throw OidcException(
        _friendlyPasskeyError(err, code),
        kind: code == 400 ? OidcErrorKind.rejected : OidcErrorKind.unavailable,
      );
    }
    final data = res.data;
    if (res.statusCode != 200 || data is! Map || data['access_token'] == null) {
      throw OidcException(
        '统一认证服务响应异常（HTTP ${res.statusCode}）',
        kind: OidcErrorKind.unavailable,
      );
    }
    return FyAuthTokenPair(
      accessToken: data['access_token'].toString(),
      refreshToken: data['refresh_token']?.toString() ?? '',
      expiresIn: (data['expires_in'] is int) ? data['expires_in'] as int : 0,
      idToken: data['id_token']?.toString(),
    );
  }

  static String _friendlyPasskeyError(String status, int code) {
    if (code == 429) return '尝试过于频繁，请稍后再试';
    return switch (status) {
      'challenge_invalid' => '验证已过期，请重试',
      'credential_not_found' => '这台设备上的通行密钥已失效，请重新绑定',
      'assertion_failed' => '通行密钥验证未通过，请重试',
      'invalid_params' => '通行密钥验证数据异常，请重试',
      _ => '通行密钥登录失败（HTTP $code，$status）',
    };
  }

  // ─────────────────────────── 内部 ───────────────────────────

  static Future<FyAuthTokenPair> _tokenRequest(
    Map<String, dynamic> body,
  ) async {
    final Response res;
    try {
      // form 编码（application/x-www-form-urlencoded 是 CORS 安全类型）：web 端发
      // 简单请求免预检；IdP token 端点双格式兼容（RFC 6749 标准形态）。
      // 用预编码字符串 + 显式头，避免 dio BaseOptions 的 application/json 盖回请求头
      // 再触发 CORS 预检（本地 E2E 实证：OPTIONS 被 nginx 405，预检失败即换令牌全断）。
      final formBody = body.entries
          .map(
            (e) =>
                '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value.toString())}',
          )
          .join('&');
      res = await _dio.post(
        ApiConstants.fyAuthTokenUrl,
        data: formBody,
        options: Options(
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          contentType: 'application/x-www-form-urlencoded',
        ),
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      final err = e.response?.data is Map
          ? (e.response!.data['error']?.toString() ?? '')
          : '';
      if (code == 400 && err == 'invalid_grant') {
        // refresh 被拒 = 会话救不回来；直连登录被拒 = 验证码不对/过期
        if (body['grant_type'] == 'refresh_token') {
          throw const OidcException(
            '登录状态已过期，请重新登录',
            kind: OidcErrorKind.rejected,
          );
        }
        if (body['grant_type'] == 'fy_qr') {
          throw const OidcException(
            '二维码登录已过期，请刷新重试',
            kind: OidcErrorKind.rejected,
          );
        }
        throw const OidcException(
          '验证码错误或已过期，请重新获取',
          kind: OidcErrorKind.rejected,
        );
      }
      if (code == 400 && err == 'unregistered') {
        if (body['grant_type'] == 'fy_email') {
          throw const OidcException(
            '该邮箱未绑定飞扬账号：请先用手机号登录，再到账号中心绑定',
            kind: OidcErrorKind.rejected,
          );
        }
        throw const OidcException(
          '该账号尚未注册飞扬统一身份，请先注册',
          kind: OidcErrorKind.rejected,
        );
      }
      if (code == 429 || err == 'slow_down') {
        throw const OidcException(
          '尝试过于频繁，请稍后再试',
          kind: OidcErrorKind.rejected,
        );
      }
      // 其余情况（超时、断网、IdP 5xx、限流、端点异常）不等于登录失效，
      // 调用方据此保留会话而不是把用户登出；只有 token 端点明确回 401 才视为被拒。
      // 拿不准时一律按「暂时不可用」处理：宁可多一次失败，也不清掉仍有效的 30 天凭证
      final kind = code == 401
          ? OidcErrorKind.rejected
          : OidcErrorKind.unavailable;
      throw OidcException('统一认证服务响应异常（HTTP $code，$err）', kind: kind);
    }
    final data = res.data;
    if (res.statusCode != 200 || data is! Map || data['access_token'] == null) {
      throw OidcException(
        '统一认证服务响应异常（HTTP ${res.statusCode}）',
        kind: OidcErrorKind.unavailable,
      );
    }
    return FyAuthTokenPair(
      accessToken: data['access_token'].toString(),
      refreshToken: data['refresh_token']?.toString() ?? '',
      expiresIn: (data['expires_in'] is int) ? data['expires_in'] as int : 0,
      idToken: data['id_token']?.toString(),
    );
  }

  /// code_verifier：48 随机字节的 base64url（64 字符，符合 RFC 7636 的 43-128 区间）
  static String _generateVerifier() => base64UrlEncode(
    List<int>.generate(48, (_) => Random.secure().nextInt(256)),
  ).replaceAll('=', '');

  static String _s256(String verifier) =>
      base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');

  static String _randomString(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rnd = Random.secure();
    return List.generate(
      length,
      (_) => chars[rnd.nextInt(chars.length)],
    ).join();
  }

  /// 仅测试使用：直接检查取消登录的识别结果。
  @visibleForTesting
  static String debugFriendlyAuthError(dynamic e) => _friendlyAuthError(e);

  static String _friendlyAuthError(dynamic e) {
    // flutter_web_auth_2：用户关闭浏览器页/取消授权。
    // 各平台插件返回的错误码大小写不一（Android 为 CANCELED），统一按小写比较
    final code = e.code?.toString().toLowerCase() ?? '';
    if (code == 'user_cancelled' || code.contains('cancel')) {
      return '已取消登录';
    }
    return '登录未完成（${_brief(e)}），请重试';
  }

  /// 错误摘要（首 100 字符）：给用户展示的报错必须带得上排查线索
  static String _brief(Object e) {
    var s = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return s.length > 100 ? '${s.substring(0, 100)}…' : s;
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

/// 续期失败的性质：决定调用方是清登录态还是保留会话。
enum OidcErrorKind {
  /// 业务流程失败（用户取消、回调校验不过、换取令牌被拒等）
  failed,

  /// IdP 明确拒绝续期：refresh 已轮换、过期或被吊销，会话无法恢复
  rejected,

  /// 暂时不可用：超时、断网、IdP 5xx。登录态仍然有效，不应登出
  unavailable,
}

/// 统一认证流程的业务异常（message 已是可直接展示的中文文案）
class OidcException implements Exception {
  final String message;
  final OidcErrorKind kind;

  const OidcException(this.message, {this.kind = OidcErrorKind.failed});

  @override
  String toString() => message;
}
