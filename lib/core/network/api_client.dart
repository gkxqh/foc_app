import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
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
  Future<bool>? _refreshing; // 401 并发时的单飞刷新
  Function()? onUnauthorized;

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  String get tokenKind => _tokenKind;
  bool get isJwtToken => _tokenKind == 'jwt';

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
          // P3：JWT 令牌 401 → 单飞静默续期 → 重试一次原请求。
          // 刷新失败（refresh 过期/被吊销）才落到旧的 401 清登出逻辑。
          if (e.response?.statusCode == 401 &&
              isJwtToken &&
              _refreshToken != null &&
              _refreshToken!.isNotEmpty &&
              e.requestOptions.extra['fyauth_retried'] != true) {
            final ok = await refreshSession();
            if (ok) {
              final opts = e.requestOptions
                ..extra['fyauth_retried'] = true
                ..headers['Authorization'] = 'Bearer $_accessToken';
              try {
                final retry = await _dio.fetch(opts);
                return handler.resolve(retry);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              }
            }
          }
          if (e.response?.statusCode == 401) {
            clearToken();
            onUnauthorized?.call();
          }
          return handler.next(e);
        },
      ),
    );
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
  Future<bool> refreshSession() {
    return _refreshing ??= _doRefreshSession().whenComplete(() {
      _refreshing = null;
    });
  }

  Future<bool> _doRefreshSession() async {
    final refresh = _refreshToken;
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final pair = await OidcService.refresh(refresh);
      await setAuthSession(accessToken: pair.accessToken, refreshToken: pair.refreshToken);
      return true;
    } catch (_) {
      // refresh 已轮换/过期/被吊销：清登出（onUnauthorized 由外层 401 路径触发）
      return false;
    }
  }

  /// 退出登录时尽力吊销 IdP 令牌家族（仅 JWT 会话有意义；网络失败静默）
  Future<void> revokeSession() async {
    final refresh = _refreshToken;
    if (isJwtToken && refresh != null && refresh.isNotEmpty) {
      await OidcService.revoke(refresh);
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
      final formData = FormData.fromMap({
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
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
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
