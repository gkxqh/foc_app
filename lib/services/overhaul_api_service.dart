import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/overhaul_constants.dart';
import '../core/network/api_client.dart';
import '../models/overhaul/overhaul_directory.dart';
import '../models/overhaul/overhaul_models.dart';
// Web 端启用 XHR withCredentials（跨源 Cookie 会话必需）；移动端为空实现
import 'overhaul_web_credentials_stub.dart'
    if (dart.library.html) 'overhaul_web_credentials_web.dart'
    as web_credentials;

/// 会话种类：决定 401 静默重登时使用哪套凭据
/// （v2.1.0 起 staff 不再静默重放，仅 technician 保留自动续绑）
enum OverhaulSessionKind { none, technician, staff }

/// 飞扬大修系统 API 服务。
/// 独立于主 ApiClient（不同站点、PHP session cookie 鉴权）：
/// - 技术员位凭主 App token 自动绑定；staff 位凭主 App token 一键 auto_login；
///   不再本地保存值班码 / 管理员账密；
/// - 请求遇 401 时仅技术员位静默重登一次再重试；
/// - cookie 仅存内存（移动端进程生命周期足够一次现场活动）；主 App 切号时无条件清空。
class OverhaulApiService {
  static final OverhaulApiService _instance = OverhaulApiService._internal();
  factory OverhaulApiService() => _instance;
  OverhaulApiService._internal() {
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 20),
        // 大修后端 4xx 也携带 JSON 错误信息（401 未登录 / 423 入口锁定），
        // 统一放行到 _handleResponse 解析，不走 Dio 异常
        validateStatus: (status) => true,
      ),
    );
    // Web 端跨源 Cookie 会话：XHR 必须带凭据（移动端为空实现，无副作用）
    web_credentials.enableOverhaulWebCredentials(_dio);
  }

  late final Dio _dio;

  // ===== 内存会话 =====
  String? _cookie;
  OverhaulAuthState? _auth;

  // 主 App 登出或切换账号后置位：此后 auth.me 带回的旧技术员一律忽略，
  // 直到凭新账号重新绑定成功；同时 staff 会话与 cookie 一并清空（防共用平板串台）
  bool _techSessionDetached = false;

  // v2.1.0 起不再保存值班码 / 管理员账密，仅保留历史遗留键的清理名单
  static const _legacyStaffKeys = [
    'overhaul_duty_code',
    'overhaul_admin_username',
    'overhaul_admin_password',
    'overhaul_last_staff_auth',
  ];

  OverhaulAuthState? get authState => _auth;

  @visibleForTesting
  Dio get debugDio => _dio;

  /// 启动时恢复状态并静默重登；顺带清除旧版本遗留的值班码/账密存档
  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _techSessionDetached = prefs.getBool(_kTechDetached) ?? false;
    await _removeLegacyStaffKeys(prefs);
    await refreshAuth(silent: true);
    // 技术员自动绑定:cookie 会话失效时凭主 App token 静默续绑
    if (_auth?.technician == null) {
      await autoBindTechnician();
    }
  }

  /// 清除历史口令凭据存档(自动绑定链路无凭据概念,仅需清历史遗留)
  Future<void> clearTechSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('overhaul_tech_account');
    await prefs.remove('overhaul_tech_password');
  }

  Future<void> _removeLegacyStaffKeys(SharedPreferences prefs) async {
    for (final key in _legacyStaffKeys) {
      await prefs.remove(key);
    }
  }

  /// 清除 staff 会话与全部历史遗留凭据（不含技术员会话）
  Future<void> clearStaffSession() async {
    _cookie = null;
    _auth = OverhaulAuthState(technician: _auth?.technician);
    final prefs = await SharedPreferences.getInstance();
    await _removeLegacyStaffKeys(prefs);
  }

  /// 主 App 登出或切号：无条件、先内存后本地地清空两套会话与 cookie。
  /// 不依赖任何网络请求结果，避免共用值班平板切号后继承上一位管理员权限。
  Future<void> clearSessionsForAccountChange() async {
    _techSessionDetached = true;
    _cookie = null;
    _auth = OverhaulAuthState();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kTechDetached, true);
    await _removeLegacyStaffKeys(prefs);
    await clearTechSession();
  }

  // ===== 底层请求 =====

  Uri _uri(String route) {
    final marker = route.indexOf('&');
    final routeName = marker == -1 ? route : route.substring(0, marker);
    final query = marker == -1 ? '' : route.substring(marker);
    return Uri.parse(
      '${OverhaulConstants.apiEntry}?route=${Uri.encodeComponent(routeName)}$query',
    );
  }

  Future<ApiResponse<T>> get<T>(
    String route, {
    OverhaulSessionKind kind = OverhaulSessionKind.none,
  }) {
    return _send<T>(() async {
      try {
        // 字节流接收，交给 _handleResponse 统一解码
        final response = await _dio.getUri<List<int>>(
          _uri(route),
          options: _options(),
        );
        return _handleResponse<T>(response);
      } on DioException catch (e) {
        return _dioError<T>(e);
      } catch (e) {
        return ApiResponse<T>(
          success: false,
          statusCode: 500,
          message: e.toString(),
        );
      }
    }, kind: kind);
  }

  Future<ApiResponse<T>> post<T>(
    String route,
    Map<String, dynamic> data, {
    OverhaulSessionKind kind = OverhaulSessionKind.none,
  }) {
    return _send<T>(() async {
      try {
        final response = await _dio.postUri<List<int>>(
          _uri(route),
          data: data,
          options: _options(),
        );
        return _handleResponse<T>(response);
      } on DioException catch (e) {
        return _dioError<T>(e);
      } catch (e) {
        return ApiResponse<T>(
          success: false,
          statusCode: 500,
          message: e.toString(),
        );
      }
    }, kind: kind);
  }

  Options _options() {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    final cookie = _cookie;
    if (cookie != null && cookie.isNotEmpty) {
      headers['Cookie'] = cookie;
    }
    return Options(headers: headers, responseType: ResponseType.bytes);
  }

  /// 401 时按会话种类静默重登一次再重试
  Future<ApiResponse<T>> _send<T>(
    Future<ApiResponse<T>> Function() task, {
    required OverhaulSessionKind kind,
  }) async {
    var res = await task();
    if (res.statusCode != 401) return res;
    final relogged = await _silentRelogin(kind);
    if (!relogged) return res;
    return task();
  }

  Future<bool> _silentRelogin(OverhaulSessionKind kind) async {
    switch (kind) {
      case OverhaulSessionKind.technician:
        // 自动绑定口径:主 App token 有效即可续会话(2026-11-28)
        final bindRes = await autoBindTechnician();
        return bindRes.success;
      case OverhaulSessionKind.staff:
        // v2.1.0：staff 会话不再静默重放账密/值班码，失效即提示一键重登
        return false;
      case OverhaulSessionKind.none:
        return false;
    }
  }

  ApiResponse<T> _handleResponse<T>(Response<List<int>> response) {
    final status = response.statusCode ?? 0;
    // 记录服务端下发的会话 cookie（PHP session）
    final setCookies = response.headers['set-cookie'];
    if (setCookies != null && setCookies.isNotEmpty) {
      final pairs = <String>{};
      for (final raw in setCookies) {
        final first = raw.split(';').first.trim();
        if (first.isNotEmpty) pairs.add(first);
      }
      if (pairs.isNotEmpty) {
        // 与已有 cookie 合并，新值优先
        final merged = <String, String>{};
        final existing = (_cookie ?? '').split(RegExp(r';\s*'));
        for (final pair in existing) {
          final eq = pair.indexOf('=');
          if (eq > 0) merged[pair.substring(0, eq)] = pair;
        }
        for (final pair in pairs) {
          final eq = pair.indexOf('=');
          if (eq > 0) merged[pair.substring(0, eq)] = pair;
        }
        _cookie = merged.values.join('; ');
      }
    }

    dynamic data;
    final bytes = response.data;
    if (bytes != null) {
      try {
        final text = utf8.decode(bytes, allowMalformed: true);
        try {
          data = text.isEmpty ? null : jsonDecode(text);
        } catch (_) {
          data = text;
        }
      } catch (_) {
        data = null;
      }
    }

    final bool success = data is Map && (data['success'] == true);
    final String? message = data is Map ? data['message']?.toString() : null;

    return ApiResponse<T>(
      success: success && status >= 200 && status < 300,
      statusCode: status,
      message: message ?? (status >= 400 ? '请求失败：HTTP $status' : null),
      data: data is Map && data.containsKey('data') ? data['data'] as T? : null,
      raw: data,
    );
  }

  ApiResponse<T> _dioError<T>(DioException e) {
    return ApiResponse<T>(
      success: false,
      statusCode: e.response?.statusCode ?? 500,
      message: e.message ?? '网络连接异常，请检查网络后重试',
    );
  }

  // ===== 鉴权 =====

  /// 拉取当前会话（staff 与 technician 可并存）
  Future<ApiResponse<OverhaulAuthState>> refreshAuth({
    bool silent = true,
  }) async {
    final res = await get<Map<String, dynamic>>('auth.me');
    if (res.success && res.data != null) {
      final state = OverhaulAuthState.fromJson(res.data!);
      // 大修后端没有独立的技术员登出端点，旧会话 cookie 仍会被服务端认出来；
      // 主账号已经换了人，就不能再认这个技术员位
      _auth = _techSessionDetached
          ? OverhaulAuthState(staff: state.staff, technician: null)
          : state;
      return ApiResponse<OverhaulAuthState>(
        success: true,
        statusCode: res.statusCode,
        data: _auth,
      );
    }
    // 未登录不算异常：清空本地会话态即可
    _auth = OverhaulAuthState();
    return ApiResponse<OverhaulAuthState>(
      success: false,
      statusCode: res.statusCode,
      message: silent ? null : res.message,
    );
  }

  static const _kTechDetached = 'overhaul_tech_detached';

  /// 仅让技术员会话失效（技术员退出用；主 App 切号走 [clearSessionsForAccountChange]）。
  /// 标记落本地存储：Web 端会话 cookie 存在浏览器里，刷新页面后仍在，标记不能只放内存
  Future<void> detachTechnicianSession() async {
    _techSessionDetached = true;
    _auth = OverhaulAuthState(staff: _auth?.staff, technician: null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kTechDetached, true);
  }

  /// 主 App 登录 token(shared_preferences 与主 ApiClient 同键 'access_token')
  Future<String?> readAppToken() async {
    // 飞扬账号的 access 仅 15 分钟有效：交给大修后端之前先让主会话续期，
    // 否则冷启动后第一次绑定送出去的多半是已过期的令牌（legacy 令牌无 refresh，此处直接返回）
    await ApiClient().refreshSession();
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    return (token != null && token.isNotEmpty) ? token : null;
  }

  /// 自动绑定技术员身份(2026-11-28):凭主 App token 免口令建立大修
  /// 技术员会话;服务端按 fy_users.role='technician' 判定,名册未收录时
  /// 自动入册。成功后清除历史口令凭据存档(手动登录链路已废弃)。
  Future<ApiResponse<dynamic>> autoBindTechnician() async {
    final appToken = await readAppToken();
    if (appToken == null) {
      return ApiResponse<dynamic>(
        success: false,
        statusCode: 401,
        message: '请先登录云上飞扬账号',
      );
    }
    final res = await post<Map<String, dynamic>>(
      'technician.auto_login',
      {'token': appToken},
    );
    if (res.success) {
      // 手动口令链路已废弃，绑定成功即清除历史口令凭据存档
      await clearTechSession();
      // 绑定用的是当前飞扬账号的令牌：从这个会话起技术员位重新有效
      _techSessionDetached = false;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_kTechDetached);
      } catch (_) {}
      await refreshAuth(silent: true);
    }
    return res;
  }

  Future<ApiResponse<dynamic>> technicianLogout() async {
    // 大修后端没有独立的技术员登出端点，本地清凭据即可
    await clearTechSession();
    _auth = OverhaulAuthState(
      staff: _auth?.staff,
      technician: null,
    );
    return ApiResponse<dynamic>(success: true, statusCode: 200);
  }

  /// 凭主 App 登录态一键建立大修 staff 会话（v2.1.0 / v9 §7.3）。
  /// 不传 [station] 时由服务端返回可用站位与自助上岗开关；
  /// 选中站位后带 [station] 再调一次完成在岗登记（与后端 staff.auto_login 契约对齐）。
  Future<ApiResponse<OverhaulStaffLoginResult>> staffAutoLogin({
    String? station,
  }) async {
    final appToken = await readAppToken();
    if (appToken == null) {
      return ApiResponse<OverhaulStaffLoginResult>(
        success: false,
        statusCode: 401,
        message: '请先登录云上飞扬账号',
      );
    }
    final payload = <String, dynamic>{'token': appToken};
    if (station != null && station.isNotEmpty) payload['station'] = station;
    final res = await post<Map<String, dynamic>>('staff.auto_login', payload);
    if (res.success) {
      // 仅清理旧版值班码/账密遗留键，绝不能调用 clearStaffSession() 清空刚收到的会话 cookie
      final prefs = await SharedPreferences.getInstance();
      await _removeLegacyStaffKeys(prefs);
      await refreshAuth(silent: true);
    }
    return ApiResponse<OverhaulStaffLoginResult>(
      success: res.success,
      statusCode: res.statusCode,
      message: res.message,
      data: OverhaulStaffLoginResult.fromJson(res.data ?? const {}),
    );
  }

  Future<ApiResponse<dynamic>> staffLogout() {
    return _send<dynamic>(() async {
      final res = await post<dynamic>('staff.logout', {});
      if (res.success) {
        await clearStaffSession();
        _auth = OverhaulAuthState(technician: _auth?.technician);
      }
      return res;
    }, kind: OverhaulSessionKind.staff);
  }

  // ===== 工单（技术员侧） =====

  /// 技术员的全部工单 + 本活动待接单池
  Future<ApiResponse<Map<String, dynamic>>> technicianOrders() {
    return get<Map<String, dynamic>>(
      'technician.orders',
      kind: OverhaulSessionKind.technician,
    );
  }

  Future<ApiResponse<dynamic>> claimOrder(String token) {
    return post<dynamic>(
      'orders.claim',
      {'token': token},
      kind: OverhaulSessionKind.technician,
    );
  }

  Future<ApiResponse<dynamic>> startRepair(int orderId) {
    return post<dynamic>(
      'orders.start_repair',
      {'order_id': orderId},
      kind: OverhaulSessionKind.technician,
    );
  }

  Future<ApiResponse<dynamic>> submitRepair({
    required int orderId,
    required String diagnosis,
    required String solution,
    required String result,
    String notes = '',
    required String technicianSignature,
  }) {
    return post<dynamic>(
      'orders.submit_repair',
      {
        'order_id': orderId.toString(),
        'diagnosis': diagnosis,
        'solution': solution,
        'result': result,
        'notes': notes,
        'technician_signature': technicianSignature,
      },
      kind: OverhaulSessionKind.technician,
    );
  }

  // ===== 工单 =====

  /// 下一可用工单号；position: 1（奇数号工位）/ 4（偶数号工位）。
  /// 服务端要求 staff 会话（任一角色）；活动锁定/未设置时返回 423/422，
  /// message 携带关闭原因。
  Future<ApiResponse<dynamic>> nextNumber(
    String position, {
    OverhaulSessionKind kind = OverhaulSessionKind.staff,
  }) {
    return get<dynamic>(
      'orders.next_number&position=${Uri.encodeComponent(position)}',
      kind: kind,
    );
  }

  // ===== 工单（值班/管理侧） =====

  /// 通用订单列表：status / limit / activity_id / q / order_no / trash 组合
  /// 当前进行中的大修活动(服务端口径:is_current=1 且 status='active')。
  /// staff 与 technician 会话均可查询;无进行中活动时 success=true 且 data=null。
  /// 技术员探测用它替代「工单上的历史活动名」——历史工单不代表当前活动。
  Future<ApiResponse<Map<String, dynamic>>> activityCurrent({
    OverhaulSessionKind kind = OverhaulSessionKind.technician,
  }) {
    return get<Map<String, dynamic>>('activity.current', kind: kind);
  }

  Future<ApiResponse<Map<String, dynamic>>> listOrders(
    Map<String, String> params, {
    OverhaulSessionKind kind = OverhaulSessionKind.staff,
  }) {
    final query = params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');
    return get<Map<String, dynamic>>(
      'orders.list${query.isEmpty ? '' : '&$query'}',
      kind: kind,
    );
  }

  Future<ApiResponse<OverhaulOrderDetail>> orderDetail(
    int orderId, {
    OverhaulSessionKind kind = OverhaulSessionKind.staff,
  }) async {
    final res = await get<Map<String, dynamic>>(
      'orders.detail&id=$orderId',
      kind: kind,
    );
    if (res.success && res.data != null) {
      return ApiResponse<OverhaulOrderDetail>(
        success: true,
        statusCode: res.statusCode,
        data: OverhaulOrderDetail.fromJson(res.data!),
      );
    }
    return ApiResponse<OverhaulOrderDetail>(
      success: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  /// 接机开单：服务端要求 admin/duty/intake 会话（fdx_require_staff）。
  Future<ApiResponse<dynamic>> createOrder(
    Map<String, dynamic> payload, {
    OverhaulSessionKind kind = OverhaulSessionKind.staff,
  }) {
    return post<dynamic>('orders.create', payload, kind: kind);
  }

  Future<ApiResponse<dynamic>> assignOrder(int orderId, int technicianId) {
    return post<dynamic>(
      'orders.assign',
      {
        'order_id': orderId.toString(),
        'technician_id': technicianId.toString(),
      },
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> claimLink(int orderId) {
    return get<Map<String, dynamic>>(
      'orders.claim_link&order_id=$orderId',
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> staffCompleteRepair({
    required int orderId,
    required String diagnosis,
    required String solution,
    required String result,
    String notes = '',
    required String technicianSignature,
  }) {
    return post<dynamic>(
      'orders.staff_complete_repair',
      {
        'order_id': orderId.toString(),
        'diagnosis': diagnosis,
        'solution': solution,
        'result': result,
        'notes': notes,
        'technician_signature': technicianSignature,
      },
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> smsNotice(int orderId) {
    return post<Map<String, dynamic>>(
      'orders.sms_notice',
      {'order_id': orderId.toString()},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> smsConfirm(int orderId) {
    return post<dynamic>(
      'orders.sms_confirm',
      {'order_id': orderId.toString()},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> pickup({
    required int orderId,
    required String customerSignature,
    String notes = '',
  }) {
    return post<dynamic>(
      'orders.pickup',
      {
        'order_id': orderId.toString(),
        'customer_signature': customerSignature,
        if (notes.isNotEmpty) 'notes': notes,
      },
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> updateOrder(Map<String, dynamic> payload) {
    return post<dynamic>('orders.update', payload, kind: OverhaulSessionKind.staff);
  }

  Future<ApiResponse<dynamic>> cancelOrder({
    required int orderId,
    required String reason,
  }) {
    return post<dynamic>(
      'orders.cancel',
      {'order_id': orderId.toString(), 'reason': reason},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> deleteOrder({
    required int orderId,
    required String reason,
  }) {
    return post<dynamic>(
      'orders.delete',
      {'order_id': orderId.toString(), 'reason': reason},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> restoreOrder(int orderId) {
    return post<dynamic>(
      'orders.restore',
      {'order_id': orderId.toString()},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> purgeOrder({
    required int orderId,
    required String orderNo,
  }) {
    return post<dynamic>(
      'orders.purge',
      {'order_id': orderId.toString(), 'order_no': orderNo},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<Map<String, dynamic>>> deletions({int limit = 200}) {
    return get<Map<String, dynamic>>(
      'orders.deletions&limit=$limit',
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<OverhaulTechStats>> techStats({
    int? activityId,
    String? start,
    String? end,
  }) async {
    final bits = <String>[
      if (activityId != null) 'activity_id=$activityId',
      if (start != null && start.isNotEmpty) 'start=$start',
      if (end != null && end.isNotEmpty) 'end=$end',
    ];
    final suffix = bits.isEmpty ? '' : '&${bits.join('&')}';
    final res = await get<Map<String, dynamic>>(
      'orders.tech_stats$suffix',
      kind: OverhaulSessionKind.staff,
    );
    if (res.success && res.data != null) {
      return ApiResponse<OverhaulTechStats>(
        success: true,
        statusCode: res.statusCode,
        data: OverhaulTechStats.fromJson(res.data!),
      );
    }
    return ApiResponse<OverhaulTechStats>(
      success: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  // ===== 留证查看 =====

  /// 拉取留证媒体字节（服务端按会话鉴权；401 时静默重登后重试一次）。
  /// 供管理后台详情的留证缩略图渲染；视频文件较大，调用方仅对图片使用。
  Future<ApiResponse<List<int>>> fetchEvidenceBytes(int evidenceId) async {
    Future<ApiResponse<List<int>>> task() async {
      try {
        final response = await _dio.getUri<List<int>>(
          _uri('evidence.view&id=$evidenceId'),
          options: Options(
            headers: {
              if ((_cookie ?? '').isNotEmpty) 'Cookie': _cookie!,
            },
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(seconds: 30),
          ),
        );
        final status = response.statusCode ?? 0;
        if (status >= 200 && status < 300 && (response.data?.isNotEmpty ?? false)) {
          return ApiResponse<List<int>>(
            success: true,
            statusCode: status,
            data: response.data,
          );
        }
        // 鉴权失败时服务端可能返回 JSON/HTML 文本而非图片
        return ApiResponse<List<int>>(
          success: false,
          statusCode: status,
          message: status == 401 ? '登录已失效' : '留证加载失败',
        );
      } on DioException catch (e) {
        return _dioError<List<int>>(e);
      } catch (e) {
        return ApiResponse<List<int>>(
          success: false,
          statusCode: 500,
          message: e.toString(),
        );
      }
    }

    var res = await task();
    if (res.statusCode == 401) {
      final relogged = await _silentRelogin(OverhaulSessionKind.staff) ||
          await _silentRelogin(OverhaulSessionKind.technician);
      if (relogged) {
        res = await task();
      }
    }
    return res;
  }

  // ===== 留证上传 =====

  /// 上传单份留证（图片 >4MB 自动压缩；post_repair 允许视频）。
  /// 与其它业务请求一样：401 时静默重登一次并重试（FormData 不可复用，
  /// 重试分支重新构建）。返回 message 遵循网页端文案风格，便于直接展示。
  Future<ApiResponse<dynamic>> uploadEvidenceFile(
    int orderId,
    String node,
    XFile file, {
    String note = '',
  }) async {
    final isVideo = file.mimeType?.startsWith('video/') == true ||
        RegExp(r'\.(mp4|mov|m4v|webm)$', caseSensitive: false)
            .hasMatch(file.name);
    final bytes = await _prepareUploadBytes(file, isVideo: isVideo);
    if (bytes == null) {
      return ApiResponse<dynamic>(
        success: false,
        statusCode: 400,
        message: isVideo
            ? '${file.name} 超过 300MB，请压缩后再传'
            : '${file.name} 超过 10MB（压缩后仍过大），请换用较小图片',
      );
    }

    Future<ApiResponse<dynamic>> task() => _postEvidenceBytes(
          orderId,
          node,
          note,
          isVideo,
          file,
          bytes,
        );

    var res = await task();
    if (res.statusCode == 401) {
      final relogged =
          await _silentRelogin(OverhaulSessionKind.technician) ||
              await _silentRelogin(OverhaulSessionKind.staff);
      if (relogged) {
        res = await task();
      }
    }
    return res;
  }

  Future<ApiResponse<dynamic>> _postEvidenceBytes(
    int orderId,
    String node,
    String note,
    bool isVideo,
    XFile file,
    List<int> bytes,
  ) async {
    try {
      final filename = isVideo
          ? (file.name.isNotEmpty ? file.name : 'video.mp4')
          : _ensureJpgName(file.name);
      final form = FormData.fromMap(<String, dynamic>{
        'order_id': orderId.toString(),
        'node': node,
        'media_type': isVideo ? 'video' : 'image',
        if (note.isNotEmpty) 'note': note,
        'file': MultipartFile.fromBytes(
          bytes,
          filename: filename,
          contentType:
              MultipartFile.lookupMediaType(filename) ??
              DioMediaType(isVideo ? 'video' : 'image', 'jpeg'),
        ),
      });
      final response = await _dio.postUri<List<int>>(
        _uri('orders.upload_evidence'),
        data: form,
        options: Options(
          headers: {
            if ((_cookie ?? '').isNotEmpty) 'Cookie': _cookie!,
            'Accept': 'application/json',
          },
          responseType: ResponseType.bytes,
          // 视频最大 300MB，现场网络上传耗时可达分钟级
          sendTimeout: isVideo
              ? const Duration(minutes: 10)
              : const Duration(seconds: 60),
          receiveTimeout: isVideo
              ? const Duration(minutes: 2)
              : const Duration(seconds: 30),
        ),
      );
      return _handleResponse<dynamic>(response);
    } on DioException catch (e) {
      return _dioError<dynamic>(e);
    } catch (e) {
      return ApiResponse<dynamic>(
        success: false,
        statusCode: 500,
        message: e.toString(),
      );
    }
  }

  /// 读取上传字节；图片 >4MB 走压缩（maxEdge 2000 / JPEG q0.82，对齐网页端），
  /// 超限（图片 >10MB、视频 >300MB）返回 null 表示拒绝。
  Future<List<int>?> _prepareUploadBytes(
    XFile file, {
    required bool isVideo,
  }) async {
    final bytes = await file.readAsBytes();
    if (isVideo) {
      return bytes.length <= 300 * 1024 * 1024 ? bytes : null;
    }
    if (bytes.length <= 4 * 1024 * 1024) return bytes;
    final compressed = await _compressImage(file, bytes);
    if (compressed == null) {
      return bytes.length <= 10 * 1024 * 1024 ? bytes : null;
    }
    return compressed.length <= 10 * 1024 * 1024 ? compressed : null;
  }

  Future<List<int>?> _compressImage(XFile file, List<int> bytes) async {
    if (kIsWeb) return bytes;
    try {
      final result = await FlutterImageCompress.compressWithList(
        Uint8List.fromList(bytes),
        minWidth: 2000,
        minHeight: 2000,
        quality: 82,
        format: CompressFormat.jpeg,
      );
      return result.toList();
    } catch (_) {
      return null;
    }
  }

  static String _ensureJpgName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'photo.jpg';
    if (RegExp(r'\.(jpe?g|png|heic|heif|webp)$', caseSensitive: false)
        .hasMatch(trimmed)) {
      return trimmed;
    }
    return '$trimmed.jpg';
  }

  // ===== 技术员管理 / 活动 / 工作台 =====

  Future<ApiResponse<List<OverhaulTechnician>>> techniciansList() async {
    final res = await get<Map<String, dynamic>>(
      'technicians.list',
      kind: OverhaulSessionKind.staff,
    );
    if (res.success && res.data != null) {
      final list = (res.data!['technicians'] as List?)
              ?.whereType<Map>()
              .map((e) => OverhaulTechnician.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [];
      return ApiResponse<List<OverhaulTechnician>>(
        success: true,
        statusCode: res.statusCode,
        data: list,
      );
    }
    return ApiResponse<List<OverhaulTechnician>>(
      success: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  Future<ApiResponse<dynamic>> technicianCreate(
    Map<String, dynamic> payload,
  ) {
    return post<dynamic>(
      'technicians.create',
      payload,
      kind: OverhaulSessionKind.staff,
    );
  }

  /// 生成技术员自助绑定码
  Future<ApiResponse<Map<String, dynamic>>> technicianBindToken(
    int technicianId,
  ) {
    return post<Map<String, dynamic>>(
      'technicians.bind_token',
      {'technician_id': technicianId.toString()},
      kind: OverhaulSessionKind.staff,
    );
  }

  /// 从云上飞扬用户表（fy_users）导入技术员
  Future<ApiResponse<Map<String, dynamic>>> importFyUsers() {
    return post<Map<String, dynamic>>(
      'technicians.import_fy_users',
      {},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<List<OverhaulActivity>>> activitiesList() async {
    final res = await get<Map<String, dynamic>>(
      'activities.list',
      kind: OverhaulSessionKind.staff,
    );
    if (res.success && res.data != null) {
      final list = (res.data!['activities'] as List?)
              ?.whereType<Map>()
              .map((e) => OverhaulActivity.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [];
      return ApiResponse<List<OverhaulActivity>>(
        success: true,
        statusCode: res.statusCode,
        data: list,
      );
    }
    return ApiResponse<List<OverhaulActivity>>(
      success: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  Future<ApiResponse<dynamic>> activityCreate(Map<String, dynamic> payload) {
    return post<dynamic>(
      'activities.create',
      payload,
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> activitySetCurrent(int activityId) {
    return post<dynamic>(
      'activities.set_current',
      {'activity_id': activityId.toString()},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> activityClearCurrent() {
    return post<dynamic>(
      'activities.clear_current',
      {},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<dynamic>> activitySetLock(int activityId, bool locked) {
    return post<dynamic>(
      'activities.set_lock',
      {'activity_id': activityId.toString(), 'locked': locked ? 1 : 0},
      kind: OverhaulSessionKind.staff,
    );
  }

  Future<ApiResponse<OverhaulDashboard>> dashboardStats() async {
    final res = await get<Map<String, dynamic>>(
      'dashboard.stats',
      kind: OverhaulSessionKind.staff,
    );
    if (res.success && res.data != null) {
      return ApiResponse<OverhaulDashboard>(
        success: true,
        statusCode: res.statusCode,
        data: OverhaulDashboard.fromJson(res.data!),
      );
    }
    return ApiResponse<OverhaulDashboard>(
      success: false,
      statusCode: res.statusCode,
      message: res.message,
    );
  }
}
