import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../core/constants/api_constants.dart';
import '../models/volunteer_models.dart';

/// 志愿积分门户（app.feiyang.ac.cn/approval）读接口的结果性质。
enum VolunteerStatus {
  ok,

  /// 未登录或登录态失效（401，续期也失败）
  unauthorized,

  /// 飞扬账号已登录，但尚未绑定志愿积分门户账号（403 unbound）
  unbound,

  /// 门户账号被停用（403 account_disabled）
  accountDisabled,

  /// 服务暂时不可用 / 网络异常（503、超时、断网），可重试
  unavailable,

  /// 其他失败
  error,
}

class VolunteerResult<T> {
  const VolunteerResult._(this.status, {this.data, this.message, this.code});

  final VolunteerStatus status;
  final T? data;
  final String? message;
  final String? code;

  bool get ok => status == VolunteerStatus.ok && data != null;
}

/// 志愿积分门户只读接口客户端（一期：`auth/me` 与 `scores/me`）。
///
/// 鉴权：沿用 App 现有飞扬 `access_token`，`Authorization: Bearer`，
/// 不带 Cookie / CSRF。access 仅 15 分钟有效，因此不持有令牌快照：每次请求
/// 现取当前令牌，401 时先让主会话续期再重试一次；续期后仍 401 才判定失效。
class VolunteerService {
  VolunteerService._();
  static final VolunteerService instance = VolunteerService._();

  late final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      // 非 2xx 统一放行到调用侧按 {error, code} 解析
      validateStatus: (_) => true,
    ),
  );

  /// 取当前登录令牌（由页面在进入时绑定到 AuthProvider）
  String? Function()? _tokenSupplier;

  /// 请求 401 时让主会话续期；true 表示拿到了新令牌
  Future<bool> Function()? _refresher;

  void bind({
    required String? Function() token,
    required Future<bool> Function() refresh,
  }) {
    _tokenSupplier = token;
    _refresher = refresh;
  }

  /// 仅测试使用：注入假 HTTP 适配器，避免测试访问真实网络。
  @visibleForTesting
  void debugAttachAdapter(HttpClientAdapter adapter) {
    _dio.httpClientAdapter = adapter;
  }

  String? get _token => _tokenSupplier?.call();

  /// 当前门户账号与页面所需常量。
  Future<VolunteerResult<VolunteerMe>> me() => _get(
    '/auth/me',
    parse: (json) {
      if (json['user'] is! Map) {
        throw const FormatException('missing user');
      }
      return VolunteerMe.fromJson(json);
    },
  );

  /// 积分总览与明细；[month] 形如 `2026-12`，省略按东八区当月。
  Future<VolunteerResult<VolunteerScores>> scores({String? month}) => _get(
    '/scores/me',
    query: month == null || month.isEmpty ? null : {'month': month},
    parse: VolunteerScores.fromJson,
  );

  Future<VolunteerResult<T>> _get<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(Map<String, dynamic>) parse,
  }) async {
    final token = _token;
    if (token == null || token.isEmpty) {
      return const VolunteerResult._(
        VolunteerStatus.unauthorized,
        message: '请先登录',
        code: 'unauthorized',
      );
    }

    var raw = await _send(path, query, token);
    if (raw.status == 401) {
      var refreshed = false;
      try {
        refreshed = await (_refresher?.call() ?? Future<bool>.value(false));
      } catch (_) {
        refreshed = false;
      }
      if (refreshed) {
        final next = _token;
        if (next != null && next.isNotEmpty) {
          raw = await _send(path, query, next);
        }
      } else {
        // 续期未成功：令牌仍在 = IdP 暂时不可达（保留会话，可重试）；
        // 令牌已清空 = 续期被拒/已登出，按登录失效处理
        final after = _token;
        if (after == null || after.isEmpty) {
          return VolunteerResult._(
            VolunteerStatus.unauthorized,
            message: raw.message ?? '登录状态已过期，请重新登录',
            code: raw.code ?? 'invalid_token',
          );
        }
        return VolunteerResult._(
          VolunteerStatus.unavailable,
          message: raw.message ?? '积分服务暂时不可用，请稍后再试',
          code: raw.code,
        );
      }
    }

    final body = raw.body;
    if (raw.status == 200 && body != null) {
      try {
        return VolunteerResult._(VolunteerStatus.ok, data: parse(body));
      } catch (_) {
        return const VolunteerResult._(
          VolunteerStatus.error,
          message: '积分数据格式异常，请稍后重试',
        );
      }
    }

    final code = raw.code;
    final message = raw.message;
    if (raw.status == 401) {
      return VolunteerResult._(
        VolunteerStatus.unauthorized,
        message: message ?? '登录状态已过期，请重新登录',
        code: code,
      );
    }
    if (raw.status == 403 && code == 'unbound') {
      return VolunteerResult._(
        VolunteerStatus.unbound,
        message: message ?? '该飞扬账号尚未绑定志愿积分门户账号',
        code: code,
      );
    }
    if (raw.status == 403 && code == 'account_disabled') {
      return VolunteerResult._(
        VolunteerStatus.accountDisabled,
        message: message ?? '志愿积分门户账号已停用，请联系门户管理员',
        code: code,
      );
    }
    if (raw.status == 503 || raw.networkError) {
      return VolunteerResult._(
        VolunteerStatus.unavailable,
        message: message ?? '积分服务暂时不可用，请稍后再试',
        code: code,
      );
    }
    return VolunteerResult._(
      VolunteerStatus.error,
      message: message ?? '积分加载失败（HTTP ${raw.status}）',
      code: code,
    );
  }

  // ─────────────────────── 二期：写操作（申请 / 审批 / 材料 / 活动） ───────────────────────

  /// 通用写请求：与只读同口径 Bearer、401 续期一次、错误码映射。
  Future<VolunteerResult<T>> _call<T>(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? data,
    required T Function(dynamic json) parse,
    Set<int> okStatuses = const {200, 201},
  }) async {
    final token = _token;
    if (token == null || token.isEmpty) {
      return const VolunteerResult._(
        VolunteerStatus.unauthorized,
        message: '请先登录',
        code: 'unauthorized',
      );
    }
    var raw = await _send(
      path,
      query,
      token,
      method: method,
      data: data,
    );
    if (raw.status == 401) {
      var refreshed = false;
      try {
        refreshed = await (_refresher?.call() ?? Future<bool>.value(false));
      } catch (_) {
        refreshed = false;
      }
      if (refreshed) {
        final next = _token;
        if (next != null && next.isNotEmpty) {
          raw = await _send(
            path,
            query,
            next,
            method: method,
            data: data,
          );
        }
      } else {
        final after = _token;
        if (after == null || after.isEmpty) {
          return VolunteerResult._(
            VolunteerStatus.unauthorized,
            message: raw.message ?? '登录状态已过期，请重新登录',
            code: raw.code ?? 'invalid_token',
          );
        }
        return VolunteerResult._(
          VolunteerStatus.unavailable,
          message: raw.message ?? '志愿积分服务暂时不可用，请稍后再试',
          code: raw.code,
        );
      }
    }
    final body = raw.body;
    if (okStatuses.contains(raw.status) && body != null) {
      try {
        return VolunteerResult._(VolunteerStatus.ok, data: parse(body));
      } catch (_) {
        return const VolunteerResult._(
          VolunteerStatus.error,
          message: '服务返回数据格式异常，请稍后重试',
        );
      }
    }
    final code = raw.code;
    final message = raw.message;
    if (raw.status == 401) {
      return VolunteerResult._(
        VolunteerStatus.unauthorized,
        message: message ?? '登录状态已过期，请重新登录',
        code: code,
      );
    }
    if (raw.status == 403 && code == 'unbound') {
      return VolunteerResult._(
        VolunteerStatus.unbound,
        message: message ?? '该飞扬账号尚未绑定志愿积分门户账号',
        code: code,
      );
    }
    if (raw.status == 403 && code == 'account_disabled') {
      return VolunteerResult._(
        VolunteerStatus.accountDisabled,
        message: message ?? '志愿积分门户账号已停用，请联系门户管理员',
        code: code,
      );
    }
    if (raw.status == 503 || raw.networkError) {
      return VolunteerResult._(
        VolunteerStatus.unavailable,
        message: message ?? '志愿积分服务暂时不可用，请稍后再试',
        code: code,
      );
    }
    return VolunteerResult._(
      VolunteerStatus.error,
      message: message ?? '操作失败（HTTP ${raw.status}）',
      code: code,
    );
  }

  // ── 申请 ──

  Future<VolunteerResult<VolunteerApplicationPage>> applications({
    bool mine = true,
    String? status,
    String? q,
    int page = 1,
    int pageSize = 50,
  }) => _call(
    'GET',
    '/applications',
    query: {
      if (mine) 'mine': '1',
      if (status != null && status.isNotEmpty) 'status': status,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'page': '$page',
      'pageSize': '$pageSize',
    },
    parse: (json) => VolunteerApplicationPage.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerApplication>> application(String id) =>
      _call(
        'GET',
        '/applications/$id',
        parse: (json) => VolunteerApplication.fromJson(
          Map<String, dynamic>.from(json as Map),
        ),
      );

  Future<VolunteerResult<VolunteerApplication>> createApplication(
    Map<String, dynamic> body,
  ) => _call(
    'POST',
    '/applications',
    data: body,
    parse: (json) => VolunteerApplication.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerApplication>> updateApplication(
    String id,
    Map<String, dynamic> body,
  ) => _call(
    'PATCH',
    '/applications/$id',
    data: body,
    parse: (json) => VolunteerApplication.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerApplication>> applicationAction(
    String id,
    String action, {
    Map<String, dynamic>? body,
  }) => _call(
    'POST',
    '/applications/$id/$action',
    data: body ?? const <String, dynamic>{},
    parse: (json) => VolunteerApplication.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerApplication>> submitApplication(String id) =>
      applicationAction(id, 'submit');

  Future<VolunteerResult<VolunteerApplication>> copyApplication(String id) =>
      applicationAction(id, 'copy');

  Future<VolunteerResult<VolunteerApplication>> cancelApplication(String id) =>
      applicationAction(id, 'cancel');

  Future<VolunteerResult<VolunteerApplication>> retryApplication(String id) =>
      applicationAction(id, 'retry');

  Future<VolunteerResult<VolunteerApplication>> refreshApplication(String id) =>
      applicationAction(id, 'refresh');

  Future<VolunteerResult<VolunteerApplication>> extendApplication(
    String id, {
    required String dueOn,
    required String note,
  }) => applicationAction(
    id,
    'extend',
    body: {'dueOn': dueOn, 'note': note},
  );

  Future<VolunteerResult<VolunteerFileItem>> uploadApplicationFile(
    String id, {
    required String name,
    required List<int> bytes,
  }) => _call(
    'POST',
    '/applications/$id/files',
    data: {'name': name, 'contentBase64': base64Encode(bytes)},
    parse: (json) => VolunteerFileItem.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<bool>> deleteApplicationFile(
    String id,
    String fileId,
  ) => _call(
    'DELETE',
    '/applications/$id/files/$fileId',
    parse: (_) => true,
  );

  // ── 活动 ──

  Future<VolunteerResult<VolunteerEventPage>> events({
    int page = 1,
    int pageSize = 50,
  }) => _call(
    'GET',
    '/events',
    query: {'page': '$page', 'pageSize': '$pageSize'},
    parse: (json) => VolunteerEventPage.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerEventDetail>> event(String id) => _call(
    'GET',
    '/events/$id',
    parse: (json) => VolunteerEventDetail.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerEventDetail>> createEvent({
    required String name,
    required String type,
    required String department,
    required String startsOn,
    required String endsOn,
  }) => _call(
    'POST',
    '/events',
    data: {
      'name': name,
      'type': type,
      'department': department,
      'startsOn': startsOn,
      'endsOn': endsOn,
    },
    parse: (json) => VolunteerEventDetail.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<VolunteerEventDetail>> updateEvent(
    String id, {
    required String name,
    required String startsOn,
    required String endsOn,
  }) => _call(
    'PATCH',
    '/events/$id',
    data: {'name': name, 'startsOn': startsOn, 'endsOn': endsOn},
    parse: (json) => VolunteerEventDetail.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<List<VolunteerApplication>>> addEventRow(
    String eventId,
    Map<String, dynamic> row,
  ) => _call(
    'POST',
    '/events/$eventId/rows',
    data: row,
    parse: (json) => _itemsFromJson(json),
  );

  Future<VolunteerResult<List<VolunteerActionResult>>> submitEventRows(
    String eventId,
    List<String> ids,
  ) => _call(
    'POST',
    '/events/$eventId/submit',
    data: {'ids': ids},
    parse: (json) => _resultsFromJson(json),
  );

  Future<VolunteerResult<List<VolunteerActionResult>>> reviewEventRows(
    String eventId,
    List<String> ids, {
    required String action,
    String note = '',
  }) => _call(
    'POST',
    '/events/$eventId/reviews',
    data: {'ids': ids, 'action': action, 'note': note},
    parse: (json) => _resultsFromJson(json),
  );

  Future<VolunteerResult<VolunteerFileItem>> uploadEventFile(
    String eventId, {
    required String name,
    required List<int> bytes,
  }) => _call(
    'POST',
    '/events/$eventId/files',
    data: {'name': name, 'contentBase64': base64Encode(bytes)},
    parse: (json) => VolunteerFileItem.fromJson(
      Map<String, dynamic>.from(json as Map),
    ),
  );

  Future<VolunteerResult<bool>> deleteEventFile(
    String eventId,
    String fileId,
  ) => _call(
    'DELETE',
    '/events/$eventId/files/$fileId',
    parse: (_) => true,
  );

  static List<VolunteerApplication> _itemsFromJson(dynamic json) {
    final map = Map<String, dynamic>.from(json as Map);
    final raw = map['items'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map)
          VolunteerApplication.fromJson(Map<String, dynamic>.from(e)),
    ];
  }

  static List<VolunteerActionResult> _resultsFromJson(dynamic json) {
    final map = Map<String, dynamic>.from(json as Map);
    final raw = map['results'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map)
          VolunteerActionResult.fromJson(Map<String, dynamic>.from(e)),
    ];
  }


  Future<_Raw> _send(
    String path,
    Map<String, dynamic>? query,
    String token, {
    String method = 'GET',
    Object? data,
  }) async {
    try {
      final res = await _dio.request<dynamic>(
        '${ApiConstants.volunteerApiBase}$path',
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );
      final resp = res.data;
      Map<String, dynamic>? body;
      if (resp is Map) {
        body = Map<String, dynamic>.from(resp);
      } else if (resp is String && resp.isNotEmpty) {
        try {
          final decoded = jsonDecode(resp);
          if (decoded is Map) body = Map<String, dynamic>.from(decoded);
        } catch (_) {}
      }
      String? code;
      String? message;
      if (body != null) {
        code = body['code']?.toString();
        message = body['error']?.toString() ?? body['message']?.toString();
      }
      return _Raw(
        status: res.statusCode ?? 0,
        body: body,
        code: code,
        message: message,
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode ?? 0;
      final respData = e.response?.data;
      if (respData is Map) {
        final map = Map<String, dynamic>.from(respData);
        return _Raw(
          status: status,
          body: map,
          code: map['code']?.toString(),
          message: map['error']?.toString() ?? map['message']?.toString(),
        );
      }
      return _Raw(
        status: status,
        networkError: true,
        message: '网络异常，请检查网络后重试',
      );
    } catch (_) {
      return _Raw(
        status: 0,
        networkError: true,
        message: '积分服务暂时不可用，请稍后再试',
      );
    }
  }
}

class _Raw {
  _Raw({
    required this.status,
    this.body,
    this.code,
    this.message,
    this.networkError = false,
  });

  final int status;
  final Map<String, dynamic>? body;
  final String? code;
  final String? message;
  final bool networkError;
}
