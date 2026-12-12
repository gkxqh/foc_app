import 'package:flutter/material.dart';

import '../models/wiki_model.dart';
import 'wiki_deep_link_stub.dart'
    if (dart.library.js_interop) 'wiki_deep_link_web.dart'
    as impl;

/// Wiki 页面路由同步用的 RouteObserver：从下一篇返回时恢复上一篇的 URL。
final RouteObserver<ModalRoute<void>> wikiRouteObserver =
    RouteObserver<ModalRoute<void>>();

/// Wiki 深链：Web 端用 `?wiki=handbook/foo/` 记住当前文章。
class WikiDeepLink {
  const WikiDeepLink._();

  /// 启动时从地址栏读取待打开的文章路径。
  static String? get launchPath {
    final raw = Uri.base.queryParameters['wiki'];
    if (raw == null || raw.trim().isEmpty) return null;
    final path = normalizeWikiPath(raw.trim());
    if (path.contains('..') ||
        path.contains('\\') ||
        path.contains('?') ||
        path.contains('#')) {
      return null;
    }
    final ok = RegExp(r'^[a-z0-9][a-z0-9/_\-]*$').hasMatch(path);
    return ok ? path : null;
  }

  static void setPath(String? path) => impl.setWikiPath(path);
}
