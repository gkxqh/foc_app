import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import 'qr_login_service.dart' show QrLoginCodec;

/// 统一飞扬账号扫码登录会话（IdP 通道）。
/// 二维码格式与旧版一致：`[fylogin];<session_id>`，存量扫码端无需改动。
class FyQrSession {
  const FyQrSession({
    required this.sessionId,
    required this.pollToken,
    required this.expiresIn,
  });

  final String sessionId;
  final String pollToken;
  final Duration expiresIn;

  String get qrPayload => QrLoginCodec.buildPayload(sessionId);
}

enum FyQrPollStatus { pending, confirmed, cancelled, expired, consumed, error }

class FyQrPollResult {
  const FyQrPollResult(this.status, {this.message});

  final FyQrPollStatus status;
  final String? message;
}

/// 扫码方（已登录设备）读取到的出码设备信息，用于确认弹窗展示。
class FyQrRequester {
  const FyQrRequester({required this.platform, required this.maskedIp});

  final String platform;
  final String maskedIp;
}

/// 统一飞扬账号扫码登录服务（IdP `?route=qr/*`）：
/// - 出码方（待登录设备）：`qr/create` → `qr/poll` 轮询 → 确认后由
///   [OidcService.exchangeQr] 凭 `poll_token` 换 JWT + 轮换 refresh；
/// - 扫码方（已登录设备）：`qr/confirm`（Bearer）scan/confirm/cancel，
///   兼容 IdP JWT 与旧版 30 天 token（IdP 侧统一解析身份）。
///
/// 扫码方调用遇到 401 时先触发主会话续期再重试一次；续期被拒由调用方
/// （AuthProvider）统一处理登录态，不在本服务内清令牌。
class FyQrLoginService {
  FyQrLoginService({
    Dio? dio,
    this.tokenProvider,
    this.refresher,
  }) : _dio = dio ?? _sharedDio;

  static final Dio _sharedDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      sendTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      // 业务状态以响应体为准（IdP 失败分支用 4xx + {success:false,status}）
      validateStatus: (_) => true,
      headers: {'Content-Type': 'application/json'},
    ),
  );

  final Dio _dio;
  final String? Function()? tokenProvider;
  final Future<bool> Function()? refresher;

  /// 最近一次失败的可展示文案
  String? lastError;

  Future<FyQrSession?> createSession({required String platform}) async {
    lastError = null;
    try {
      final res = await _dio.post(
        ApiConstants.fyAuthQrCreateUrl,
        data: {'platform': platform},
      );
      final data = res.data;
      if (res.statusCode != 200 || data is! Map || data['success'] != true) {
        final status = data is Map ? data['status']?.toString() : null;
        lastError = status == 'rate_limited'
            ? '操作过于频繁，请稍后再试'
            : '二维码生成失败，请检查网络后重试';
        return null;
      }
      final sessionId = data['session_id']?.toString() ?? '';
      final pollToken = data['poll_token']?.toString() ?? '';
      if (sessionId.isEmpty || pollToken.isEmpty) {
        lastError = '二维码生成失败，请检查网络后重试';
        return null;
      }
      final seconds = int.tryParse(data['expires_in']?.toString() ?? '') ?? 120;
      return FyQrSession(
        sessionId: sessionId,
        pollToken: pollToken,
        expiresIn: Duration(seconds: seconds <= 0 ? 120 : seconds),
      );
    } catch (_) {
      lastError = '二维码生成失败，请检查网络后重试';
      return null;
    }
  }

  Future<FyQrPollResult> poll(FyQrSession session) async {
    try {
      final res = await _dio.post(
        ApiConstants.fyAuthQrPollUrl,
        data: {'poll_token': session.pollToken},
      );
      final data = res.data;
      if (data is! Map) {
        return const FyQrPollResult(FyQrPollStatus.error, message: '网络连接异常');
      }
      final status = data['status']?.toString() ?? '';
      if (data['success'] != true) {
        if (status == 'session_not_found') {
          return const FyQrPollResult(FyQrPollStatus.expired);
        }
        return FyQrPollResult(
          FyQrPollStatus.error,
          message: status == 'rate_limited' ? '操作过于频繁，请稍后再试' : '网络连接异常',
        );
      }
      switch (status) {
        case 'pending':
          return const FyQrPollResult(FyQrPollStatus.pending);
        case 'confirmed':
          return const FyQrPollResult(FyQrPollStatus.confirmed);
        case 'cancelled':
          return const FyQrPollResult(FyQrPollStatus.cancelled);
        case 'expired':
          return const FyQrPollResult(FyQrPollStatus.expired);
        case 'consumed':
          return const FyQrPollResult(FyQrPollStatus.consumed);
        default:
          return FyQrPollResult(
            FyQrPollStatus.error,
            message: '未知状态：$status',
          );
      }
    } catch (_) {
      // 瞬时网络错误不打断轮询：调用方按 error 继续下一轮
      return const FyQrPollResult(FyQrPollStatus.error, message: '网络连接异常');
    }
  }

  /// 扫码方：读取会话并标记已扫码；失败返回 null，文案见 [lastError]
  Future<FyQrRequester?> scan(String sessionId) async {
    lastError = null;
    try {
      final res = await _authedPost(
        ApiConstants.fyAuthQrConfirmUrl,
        {'session_id': sessionId, 'mode': 'scan'},
      );
      final data = res.data;
      if (res.statusCode == 200 && data is Map && data['success'] == true) {
        return FyQrRequester(
          platform: data['requester_platform']?.toString() ?? '',
          maskedIp: data['requester_ip']?.toString() ?? '',
        );
      }
      lastError = _errorOf(res);
      return null;
    } catch (_) {
      lastError = '网络异常，请检查网络后重试';
      return null;
    }
  }

  /// 扫码方：确认登录；返回 null 表示成功，否则为错误文案
  Future<String?> confirm(String sessionId) async {
    try {
      final res = await _authedPost(
        ApiConstants.fyAuthQrConfirmUrl,
        {'session_id': sessionId, 'mode': 'confirm'},
      );
      final data = res.data;
      if (res.statusCode == 200 && data is Map && data['success'] == true) {
        return null;
      }
      return _errorOf(res);
    } catch (_) {
      return '网络异常，请检查网络后重试';
    }
  }

  /// 扫码方：拒绝本次登录（尽力而为，失败不提示）
  Future<void> cancel(String sessionId) async {
    try {
      await _authedPost(
        ApiConstants.fyAuthQrConfirmUrl,
        {'session_id': sessionId, 'mode': 'cancel'},
      );
    } catch (_) {}
  }

  // ─────────────────────────── 内部 ───────────────────────────

  Options _authOptions(String? token) => Options(
    headers: {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    },
  );

  Future<Response<dynamic>> _authedPost(
    String url,
    Map<String, dynamic> body,
  ) async {
    var token = tokenProvider?.call();
    var res = await _dio.post(url, data: body, options: _authOptions(token));
    if (res.statusCode == 401 && refresher != null) {
      final ok = await refresher!();
      if (ok) {
        token = tokenProvider?.call();
        res = await _dio.post(url, data: body, options: _authOptions(token));
      }
    }
    return res;
  }

  static String _errorOf(Response<dynamic> res) {
    final data = res.data;
    final status = data is Map ? (data['status']?.toString() ?? '') : '';
    if (res.statusCode == 401 || status == 'unauthorized') {
      return '登录状态已失效，请重新登录后再试';
    }
    return switch (status) {
      'session_not_found' => '登录码无效或已过期',
      'session_expired' => '登录码已过期，请在待登录设备上刷新二维码',
      'session_cancelled' => '该登录请求已被拒绝',
      'session_used' => '该登录码已被使用',
      'session_confirmed' => '该登录码已确认，请勿重复操作',
      'account_unavailable' => '当前账号不可授权其他设备登录',
      'invalid_params' => '登录码无效',
      _ => '操作失败，请稍后重试',
    };
  }
}
