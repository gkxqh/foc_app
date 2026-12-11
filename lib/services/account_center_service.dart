import 'package:dio/dio.dart';

/// 飞扬账号中心（account.feiyang.ac.cn）原生接口客户端。
///
/// App 用登录态 token 走 Bearer 通道（服务端 currentIdentityApi：IdP JWT
/// 优先、App 30 天 token 兼容）。旧版 legacy token 未关联飞扬身份时服务端
/// 返回 401，调用方据此引导用户重新登录升级。
///
/// 端点全部 POST：JSON 请求体，响应 `{success, ...}`；401 时 success=false。
class AccountCenterService {
  AccountCenterService._();
  static final AccountCenterService instance = AccountCenterService._();

  static const _entry = 'https://account.feiyang.ac.cn/';

  late final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      // 统一放行到调用侧解析，不走 Dio 异常
      validateStatus: (_) => true,
    ),
  );

  String? token;

  void updateToken(String? token) => this.token = token;

  Options _opts() => Options(
    headers: {
      if (token != null && token!.isNotEmpty)
        'Authorization': 'Bearer $token',
    },
  );

  Future<Map<String, dynamic>> _call(
    String route, [
    Map<String, dynamic>? body,
  ]) async {
    try {
      final res = await _dio.post<dynamic>(
        _entry,
        queryParameters: {'route': route},
        data: body ?? <String, dynamic>{},
        options: _opts(),
      );
      final data = res.data;
      if (data is Map<String, dynamic>) return data;
      return {'success': false, 'message': '响应格式异常'};
    } on DioException catch (e) {
      return {'success': false, 'message': '网络错误：${e.type.name}'};
    }
  }

  // ─────────────── 账号信息聚合 ───────────────

  /// 资料总览：identity{id,nickname,campus,phone_masked,email,student_no,
  /// avatar_url,role,department,member_since} + passkey_count + tech{...}
  Future<Map<String, dynamic>> summary() => _call('account/summary');

  // ─────────────── 资料 ───────────────

  /// 修改资料：{nickname?, campus?, student_no?}
  Future<Map<String, dynamic>> updateProfile(
    Map<String, dynamic> fields,
  ) => _call('account/profile', fields);

  /// 头像上传（multipart，字段名 file）
  Future<Map<String, dynamic>> uploadAvatar(String filePath) async {
    try {
      final form = FormData.fromMap(<String, dynamic>{
        'file': await MultipartFile.fromFile(filePath),
      });
      final res = await _dio.post<dynamic>(
        _entry,
        queryParameters: {'route': 'account/avatar'},
        data: form,
        options: _opts(),
      );
      final data = res.data;
      if (data is Map<String, dynamic>) return data;
      return {'success': false, 'message': '响应格式异常'};
    } on DioException catch (e) {
      return {'success': false, 'message': '网络错误：${e.type.name}'};
    }
  }

  // ─────────────── 邮箱 ───────────────

  /// 发送绑定验证码：{email, purpose:'bind'}
  Future<Map<String, dynamic>> emailSend(String email) =>
      _call('email/send', {'email': email, 'purpose': 'bind'});

  /// 提交绑定：{email, code(6 位)}
  Future<Map<String, dynamic>> emailBind(String email, String code) =>
      _call('email/bind', {'email': email, 'code': code});

  // ─────────────── 通行密钥 ───────────────

  /// 通行密钥列表：passkeys[{id,name,backup_eligible,last_used_at,created_at}]
  Future<Map<String, dynamic>> passkeys() => _call('passkey/list');

  /// 删除通行密钥：{id}
  Future<Map<String, dynamic>> passkeyDelete(int id) =>
      _call('passkey/delete', {'id': id});

  // ─────────────── 登录设备 ───────────────

  /// 设备列表：sessions[{id,current,device,auth,ip,login_at,last_used}]
  Future<Map<String, dynamic>> sessions() => _call('account/sessions');

  /// 下线指定设备：{id（会话 id 前 12 位）}
  Future<Map<String, dynamic>> sessionRevoke(String id) =>
      _call('account/sessions_revoke_one', {'id': id});

  /// 下线全部设备（含网页当前会话）
  Future<Map<String, dynamic>> sessionsRevokeAll() =>
      _call('account/sessions_revoke');
}
