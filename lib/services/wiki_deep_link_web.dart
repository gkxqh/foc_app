import 'package:web/web.dart' as web;

/// Web：把当前 Wiki 路径写进查询串（replaceState，不新增历史条目，
/// 不干扰 Flutter 自己的前进/后退）。刷新与分享都能恢复到同一篇文章。
void setWikiPath(String? path) {
  final base = Uri.base;
  final params = Map<String, String>.from(base.queryParameters);
  if (path == null || path.isEmpty) {
    params.remove('wiki');
  } else {
    params['wiki'] = path;
  }
  // 注意：Uri.replace(queryParameters: null) 表示「保持原 query」，
  // 并不会删掉 ?wiki=。所以这里重建 Uri：params 为空时 queryParameters
  // 传 null，得到真正的无查询串地址，刷新才不会回到上一篇 Wiki。
  final uri = Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: base.path,
    queryParameters: params.isEmpty ? null : params,
    fragment: base.fragment.isEmpty ? null : base.fragment,
  );
  web.window.history.replaceState(null, '', uri.toString());
}
