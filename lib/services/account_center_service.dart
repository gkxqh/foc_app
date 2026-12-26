import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// 飞扬账号中心（account.feiyang.ac.cn）原生接口客户端。
///
/// App 用登录态 token 走 Bearer 通道（服务端 currentIdentityApi：IdP JWT
/// 优先、App 30 天 token 兼容）。旧版 legacy token 未关联飞扬身份时服务端
/// 返回 401，调用方据此引导用户重新登录升级。
///
/// 端点全部 POST：JSON 请求体，响应 `{success, ...}`；401 时 success=false。
///
/// 飞扬账号的 access 仅 15 分钟有效，所以这里不持有令牌快照：每次请求现取
/// 当前令牌，遇到 401 先让主会话续期再重试一次。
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

  /// 取当前登录令牌（由页面在进入时绑定到 AuthProvider）
  String? Function()? _tokenSupplier;

  /// 请求遇 401 时的续期回调；返回 false 表示无法续期（legacy 令牌或网络异常）
  Future<bool> Function()? _refresher;

  /// 页面进入时调用：token 取当前登录令牌，refresh 让 JWT 会话续期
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

  Options _opts() => Options(
    headers: {
      if (_token != null && _token!.isNotEmpty)
        'Authorization': 'Bearer $_token',
    },
  );

  // ─────────────── 账号信息聚合 ───────────────

  /// 资料总览：identity{id,nickname,campus,phone_masked,email,student_no,
  /// avatar_url,role,department,member_since} + passkey_count + tech{...}
  Future<Map<String, dynamic>> summary() => _call('account/summary');

  // ─────────────── 资料 ───────────────

  /// 修改资料：{nickname?, campus?, student_no?}
  Future<Map<String, dynamic>> updateProfile(
    Map<String, dynamic> fields,
  ) => _call('account/profile', fields);

  /// 头像上传（multipart，字段名 file）。按字节读取后上传：
  /// MultipartFile.fromFile 依赖 dart:io，在 Web 上不可用。
  Future<Map<String, dynamic>> uploadAvatar(XFile file) async {
    try {
      final bytes = await file.readAsBytes();
      final name = file.name.trim().isNotEmpty ? file.name.trim() : 'avatar.jpg';
      FormData buildForm() => FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(
          bytes,
          filename: name,
          contentType:
              MultipartFile.lookupMediaType(name) ??
              DioMediaType('image', 'jpeg'),
        ),
      });
      // 表单只能消费一次：401 续期后重试必须重建
      var res = await _sendMultipart('account/avatar', buildForm());
      if (_isUnauthorized(res)) {
        if (await _refreshThenRetry()) {
          res = await _sendMultipart('account/avatar', buildForm());
        }
      }
      return res;
    } on DioException catch (e) {
      return {'success': false, 'message': '网络错误：${e.type.name}'};
    } catch (e) {
      return {'success': false, 'message': '上传失败：$e'};
    }
  }

  // ─────────────── 邮箱 ───────────────

  /// 发送绑定验证码：{email, purpose:'bind'}
  Future<Map<String, dynamic>> emailSend(String email) =>
      _call('email/send', {'email': email, 'purpose': 'bind'});

  /// 提交绑定：{email, code(6 位)}
  Future<Map<String, dynamic>> emailBind(String email, String code) =>
      _call('email/bind', {'email': email, 'code': code});

  // ─────────────── 微信绑定 ───────────────

  /// 解绑当前账号的微信小程序绑定（服务端要求已绑定手机号）
  Future<Map<String, dynamic>> unbindWechat() => _call('account/unbind_wechat');

  // ─────────────── 通行密钥 ───────────────

  /// 通行密钥列表：passkeys[{id,name,backup_eligible,last_used_at,created_at}]
  Future<Map<String, dynamic>> passkeys() => _call('passkey/list');

  /// 删除通行密钥：{id}
  Future<Map<String, dynamic>> passkeyDelete(int id) =>
      _call('passkey/delete', {'id': id});

  /// 注册挑战：{options:{publicKey: PublicKeyCredentialCreationOptions}}（W3C JSON 序列化，
  /// challenge/excludeCredentials 已内含且与登录态绑定）；需登录态（Bearer JWT）。
  Future<Map<String, dynamic>> passkeyRegisterOptions() =>
      _call('passkey/register_options');

  /// 提交注册 attestation：{name, credential:{id, credentialId, rawId,
  /// clientDataJSON, attestationObject}}（字段均为 base64url）
  Future<Map<String, dynamic>> passkeyRegisterVerify({
    required String name,
    required Map<String, dynamic> credential,
  }) => _call('passkey/register_verify', {'name': name, 'credential': credential});

  /// 登录挑战（匿名；同 IP 每小时 60 次）：
  /// {options:{publicKey: PublicKeyCredentialRequestOptions}}（空 allowCredentials，
  /// 即可发现凭据免用户名登录；已携带的旧令牌头会被服务端忽略）
  Future<Map<String, dynamic>> passkeyLoginOptions() =>
      _call('passkey/login_options');

  // ─────────────── 登录设备 ───────────────

  /// 设备列表：sessions[{id,current,device,auth,ip,login_at,last_used}]
  Future<Map<String, dynamic>> sessions() => _call('account/sessions');

  /// 下线指定设备：{id（会话 id 前 12 位）}
  Future<Map<String, dynamic>> sessionRevoke(String id) =>
      _call('account/sessions_revoke_one', {'id': id});

  /// 下线全部设备（含网页当前会话）
  Future<Map<String, dynamic>> sessionsRevokeAll() =>
      _call('account/sessions_revoke');

  // ─────────────── 内部 ───────────────

  /// 服务端对未携带有效身份的请求返回 {success:false, status:'unauthorized'}
  static bool _isUnauthorized(Map<String, dynamic> res) =>
      res['status'] == 'unauthorized';

  /// 让主会话续期；true 表示拿到了新令牌，可以重试
  Future<bool> _refreshThenRetry() async {
    try {
      return await (_refresher?.call() ?? Future<bool>.value(false));
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _call(
    String route, [
    Map<String, dynamic>? body,
  ]) async {
    var res = await _send(route, body);
    if (_isUnauthorized(res) && await _refreshThenRetry()) {
      res = await _send(route, body);
    }
    return res;
  }

  Future<Map<String, dynamic>> _send(
    String route,
    Map<String, dynamic>? body,
  ) async {
    try {
      final res = await _dio.post<dynamic>(
        _entry,
        queryParameters: {'route': route},
        data: body ?? <String, dynamic>{},
        options: _opts(),
      );
      return _unwrap(res.data);
    } on DioException catch (e) {
      return {'success': false, 'message': '网络错误：${e.type.name}'};
    }
  }

  Future<Map<String, dynamic>> _sendMultipart(
    String route,
    FormData form,
  ) async {
    final res = await _dio.post<dynamic>(
      _entry,
      queryParameters: {'route': route},
      data: form,
      options: _opts().copyWith(contentType: 'multipart/form-data'),
    );
    return _unwrap(res.data);
  }

  Map<String, dynamic> _unwrap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    return {'success': false, 'message': '响应格式异常'};
  }
}
