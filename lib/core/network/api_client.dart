import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../services/oidc_service.dart';
import '../constants/api_constants.dart';

class ApiResponse<T> {
  final bool success;
  final int statusCode;
  final String? message;
  final T? data;
  final dynamic raw;

  ApiResponse({
    required this.success,
    required this.statusCode,
    this.message,
    this.data,
    this.raw,
  });
}

/// 一次续期的结果。只有 [rejected] 才代表登录态确实救不回来；
/// [unavailable]（超时、断网、IdP 5xx）时登录态必须原样保留。
enum RefreshOutcome { rotated, rejected, unavailable }

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late Dio _dio;
  String? _accessToken;
  // P3 统一身份认证：令牌类型与轮换 refresh。
  // jwt —— IdP 签发的 RS256（15 分钟），401 时凭 refresh 静默续期后重试；
  // legacy —— focapi 30 天随机串（短信/扫码/注册登录），无续期，401 即重登。
  String? _refreshToken;
  String _tokenKind = 'legacy';
  Future<RefreshOutcome>? _refreshing; // 401 并发时的单飞刷新

  /// 登录态确定失效（legacy 401，或 JWT 续期被 IdP 拒绝）且本地已清空后触发
  Function()? onUnauthorized;

  /// JWT 续期成功、新令牌对已落库后触发（参数为新的 access / refresh）。
  /// 持有令牌副本的地方（本机保存的账号）据此同步，否则副本里的 refresh 随轮换作废
  void Function(String accessToken, String refreshToken)? onSessionRotated;

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  String get tokenKind => _tokenKind;
  bool get isJwtToken => _tokenKind == 'jwt';
  bool get hasRefreshToken =>
      _refreshToken != null && _refreshToken!.isNotEmpty;

  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.rootApiUrl,
        connectTimeout: const Duration(seconds: 15),
        // 图片上传的发送阶段不受 receiveTimeout 约束，必须单独设 sendTimeout，
        // 否则链路停滞时请求无限挂起、页面 loading 永久卡死
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_accessToken != null && _accessToken!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_accessToken';
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          if (e.response?.statusCode != 401) return handler.next(e);
          final opts = e.requestOptions;
          final retried = opts.extra['fyauth_retried'] == true;

          // 请求发出后令牌已被别的请求续期：直接带新令牌重试，不再续期一次
          //（多余的一次轮换会白白消耗 refresh，旧 refresh 一旦被重放还会触发整族吊销）
          final sent = opts.headers['Authorization'];
          if (!retried &&
              isJwtToken &&
              _accessToken != null &&
              sent != null &&
              sent != 'Bearer $_accessToken') {
            return _retryInto(opts, handler);
          }

          // P3：JWT 令牌 401 → 单飞静默续期 → 重试一次原请求
          if (!retried && isJwtToken && hasRefreshToken) {
            final outcome = await refreshSessionDetailed();
            if (outcome == RefreshOutcome.rotated) {
              return _retryInto(opts, handler);
            }
            if (outcome == RefreshOutcome.rejected) {
              // 续期被 IdP 明确拒绝：令牌已在续期流程里清空，这里只负责通知登出
              onUnauthorized?.call();
              return handler.next(e);
            }
            // 暂时不可用（超时/断网/IdP 5xx）：保留登录态，把这次请求当作网络异常返回。
            // 绝不能在此清令牌——那等于一次网络抖动就作废 30 天的登录凭证
            return handler.next(
              DioException(
                requestOptions: opts,
                type: DioExceptionType.connectionError,
                error: e.error,
                message: '网络异常，暂时无法刷新登录状态，请稍后重试',
              ),
            );
          }

          // legacy 令牌 401，或续期后重试仍 401：登录态确定失效
          await clearToken();
          onUnauthorized?.call();
          return handler.next(e);
        },
      ),
    );
  }

  /// 带当前令牌重试一次。FormData 只能被消费一次，续期后重试必须重建表单
  /// （由发起方在 extra['fyauth_form_builder'] 里提供构建函数）
  Future<Response<dynamic>> _retry(RequestOptions opts) async {
    opts.extra['fyauth_retried'] = true;
    opts.headers['Authorization'] = 'Bearer $_accessToken';
    final rebuild = opts.extra['fyauth_form_builder'];
    if (opts.data is FormData && rebuild is FormData Function()) {
      opts.data = rebuild();
    }
    return _dio.fetch(opts);
  }

  /// 重试结果交还拦截器链；重试自身抛出的异常也作为错误继续传递。
  /// 重试仍 401 时，登出通知已由重试请求自己那一轮拦截器发出，这里只转发错误
  Future<void> _retryInto(
    RequestOptions opts,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      handler.resolve(await _retry(opts));
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  /// 仅测试使用：替换底层 HTTP 适配器（模拟 401 / 5xx 等响应）
  @visibleForTesting
  void debugUseAdapter(HttpClientAdapter adapter) {
    _dio.httpClientAdapter = adapter;
  }

  /// 仅测试使用：直接设置内存中的登录令牌，不落 SharedPreferences。
  /// （供 AuthProvider 的测试钩子调用，故不加 @visibleForTesting 限制。）
  void debugSetSession({
    required String accessToken,
    String? refreshToken,
    String tokenKind = 'jwt',
  }) {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _tokenKind = tokenKind;
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString('access_token');
    _refreshToken = prefs.getString('refresh_token');
    _tokenKind = prefs.getString('token_kind') ?? 'legacy';
  }

  /// 旧链路（短信/扫码/注册登录，30 天随机串）：无 refresh，401 即重登
  Future<void> setToken(String token) async {
    _accessToken = token;
    _refreshToken = null;
    _tokenKind = 'legacy';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', token);
    await prefs.remove('refresh_token');
    await prefs.setString('token_kind', 'legacy');
  }

  /// 统一身份认证令牌对（P3）：JWT access + 轮换 refresh
  Future<void> setAuthSession({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _tokenKind = 'jwt';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', accessToken);
    await prefs.setString('refresh_token', refreshToken);
    await prefs.setString('token_kind', 'jwt');
  }

  /// 静默续期（单飞）：并发 401 只发一次刷新，其余共享结果。
  /// 返回 true 表示拿到新令牌且已落库，调用方可重试原请求。
  Future<bool> refreshSession() async =>
      await refreshSessionDetailed() == RefreshOutcome.rotated;

  /// 静默续期，带结果性质。rejected 时本地令牌已清空；unavailable 时原样保留
  Future<RefreshOutcome> refreshSessionDetailed() {
    return _refreshing ??= _doRefreshSession().whenComplete(() {
      _refreshing = null;
    });
  }

  Future<RefreshOutcome> _doRefreshSession() async {
    final refresh = _refreshToken;
    if (refresh == null || refresh.isEmpty) return RefreshOutcome.rejected;
    try {
      final pair = await OidcService.refresh(refresh);
      await setAuthSession(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      onSessionRotated?.call(pair.accessToken, pair.refreshToken);
      return RefreshOutcome.rotated;
    } on OidcException catch (e) {
      if (e.kind == OidcErrorKind.rejected) {
        // refresh 已轮换/过期/被吊销：清本地令牌（登出通知由外层 401 路径触发）
        await clearToken();
        return RefreshOutcome.rejected;
      }
      return RefreshOutcome.unavailable;
    } catch (_) {
      return RefreshOutcome.unavailable;
    }
  }

  /// 退出登录时尽力吊销 IdP 令牌家族（仅 JWT 会话有意义；网络失败静默）
  Future<void> revokeSession() async {
    final refresh = _refreshToken;
    if (isJwtToken && refresh != null && refresh.isNotEmpty) {
      await OidcService.revoke(refresh);
    }
  }

  /// 只吊销当前 access token，保留 refresh 令牌族。
  /// 用于「记住此设备」：退出后本机账号仍可凭 refresh 快速续期登录。
  Future<void> revokeAccessToken() async {
    final access = _accessToken;
    if (isJwtToken && access != null && access.isNotEmpty) {
      await OidcService.revoke(access);
    }
  }

  Future<void> clearToken() async {
    _accessToken = null;
    _refreshToken = null;
    _tokenKind = 'legacy';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('token_kind');
  }

  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get(path, queryParameters: queryParameters);
      return _handleResponse<T>(response);
    } on DioException catch (e) {
      return _handleDioError<T>(e);
    } catch (e) {
      return ApiResponse<T>(
        success: false,
        statusCode: 500,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _handleResponse<T>(response);
    } on DioException catch (e) {
      return _handleDioError<T>(e);
    } catch (e) {
      return ApiResponse<T>(
        success: false,
        statusCode: 500,
        message: e.toString(),
      );
    }
  }

  // 图片上传统一收 XFile 并按字节读取：MultipartFile.fromFile 依赖 dart:io，
  // web 端会抛 "MultipartFile is only supported where dart:io is available"
  Future<ApiResponse<String>> uploadImage(XFile file) async {
    try {
      final String uuid = const Uuid().v4();
      final bytes = await file.readAsBytes();
      // web 端文件名可能是 blob URL 派生的空名，兜底扩展名保证服务端/七牛可识别类型
      final filename = _uploadFileName(file.name, uuid);

      // 表单按需构建：令牌过期时拦截器续期后会重试一次，而 FormData 只能消费一次
      FormData buildForm() => FormData.fromMap({
        'key': 'fyMiniprogam/$uuid',
        'file': MultipartFile.fromBytes(
          bytes,
          filename: filename,
          contentType:
              MultipartFile.lookupMediaType(filename) ??
              DioMediaType('image', 'jpeg'),
        ),
      });

      final response = await _dio.post(
        ApiConstants.userAvatar,
        data: buildForm(),
        options: Options(
          contentType: 'multipart/form-data',
          extra: {'fyauth_form_builder': buildForm},
        ),
      );

      dynamic resData = response.data;
      if (resData is String) {
        resData = jsonDecode(resData);
      }

      if (resData is Map &&
          (resData['success'] == true || resData['success'] == 1)) {
        final url =
            resData['rawdata']?.toString() ?? resData['data']?.toString() ?? '';
        return ApiResponse<String>(success: true, statusCode: 200, data: url);
      }
      String? message;
      if (resData is Map) {
        message = resData['message']?.toString();
      }
      return ApiResponse<String>(
        success: false,
        statusCode: response.statusCode ?? 500,
        message: message ?? '图片上传失败',
      );
    } on DioException catch (e) {
      return _handleDioError<String>(e);
    } catch (e) {
      return ApiResponse<String>(
        success: false,
        statusCode: 500,
        message: e.toString(),
      );
    }
  }

  /// 从 XFile 文件名生成上传文件名；无扩展名（web blob 场景）时兜底 .jpg
  static String _uploadFileName(String name, String uuid) {
    final trimmed = name.trim();
    final dot = trimmed.lastIndexOf('.');
    if (trimmed.isNotEmpty && dot > 0 && dot < trimmed.length - 1) {
      return trimmed;
    }
    return '$uuid.jpg';
  }

  ApiResponse<T> _handleResponse<T>(Response response) {
    dynamic data = response.data;
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }

    final bool success =
        data is Map && (data['success'] == true || data['success'] == 1);
    final String? message = data is Map ? data['message']?.toString() : null;

    return ApiResponse<T>(
      success: success,
      statusCode: response.statusCode ?? 200,
      message: message,
      data: (data is Map && data.containsKey('data'))
          ? data['data'] as T?
          : data as T?,
      raw: data,
    );
  }

  ApiResponse<T> _handleDioError<T>(DioException e) {
    String? message;
    final resData = e.response?.data;
    if (resData is Map) {
      message = resData['message']?.toString();
    } else if (resData is String && resData.isNotEmpty) {
      message = resData;
    }
    message ??= e.message ?? '网络连接异常';

    return ApiResponse<T>(
      success: false,
      statusCode: e.response?.statusCode ?? 500,
      message: message,
      raw: resData,
    );
  }
}
