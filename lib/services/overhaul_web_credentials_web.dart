import 'package:dio/dio.dart';
import 'package:dio/browser.dart';

/// Web 平台：跨源凭据请求需 XHR withCredentials=true，
/// 否则浏览器不随请求携带/存储大修会话 Cookie（FDXSESSID/FDXTECH），
/// 登录成功后 session 仍无法维持。服务端配合 SameSite=None; Secure +
/// CORS 白名单（focapi 站点 nginx 配置，2026-11-27）。
void enableOverhaulWebCredentials(Dio dio) {
  final adapter = dio.httpClientAdapter;
  if (adapter is BrowserHttpClientAdapter) {
    adapter.withCredentials = true;
  }
}
