import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/wiki_model.dart';

/// Wiki 加载失败：[offline] 为真表示拿到的是离线缓存（调用方可提示数据可能滞后）。
class WikiException implements Exception {
  WikiException(this.message, {this.offline = false});
  final String message;
  final bool offline;
  @override
  String toString() => message;
}

/// 一次页面源加载的结果：正文 + 是否来自离线缓存。
class WikiSource {
  const WikiSource({required this.markdown, required this.offline});

  final String markdown;
  final bool offline;
}

/// 上一篇 / 下一篇（按 Wiki 导航顺序）。
class WikiNeighbors {
  const WikiNeighbors({this.previous, this.next});

  final WikiPageMeta? previous;
  final WikiPageMeta? next;

  bool get isEmpty => previous == null && next == null;
}

/// Wiki 知识库数据服务（2.1）。
///
/// 数据链路：focapi 代理 MkDocs 产物（静态站无 CORS 头，web 端直连会被拦）。
/// 离线策略：索引、manifest 与最近读过的页面落盘 SharedPreferences——活动现场
/// 网络差也能查。
class WikiService {
  static final WikiService instance = WikiService._();

  WikiService._();

  final ApiClient _client = ApiClient();
  // 公开静态资源（manifest / 图片）不带登录态，避免触发不必要的 CORS 预检
  final Dio _publicDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  List<WikiDoc>? _index; // 会话内缓存
  WikiManifest? _manifest; // 导航/元信息（构建产物，缺失时由索引合成）
  Future<WikiManifest>? _manifestLoading;

  static const _kIndexCache = 'wiki_index_cache';
  static const _kManifestCache = 'wiki_manifest_cache';
  static const _kSourceCacheList = 'wiki_src_cache_list'; // LRU 顺序的路径表
  static const _kSourceCachePrefix = 'wiki_src_';
  static const _kRecent = 'wiki_recent';
  static const _maxSourceCache = 8;
  static const _maxRecent = 12;

  /// 拉全站索引。[force] 为真跳过会话缓存（下拉刷新）。
  /// 网络失败时回退落盘缓存；都没有才抛 [WikiException]。
  Future<List<WikiDoc>> loadIndex({bool force = false}) async {
    if (!force && _index != null) return _index!;
    try {
      final res = await _client.get<Map<String, dynamic>>(
        ApiConstants.wikiIndex,
      );
      if (res.statusCode == 200 && res.data is Map) {
        final docsRaw = (res.data as Map)['docs'];
        if (docsRaw is List) {
          final docs = docsRaw
              .whereType<Map>()
              .map((d) => WikiDoc.fromJson(Map<String, dynamic>.from(d)))
              .toList();
          _index = docs;
          // 落盘整份 docs（853KB 级别，可接受）；失败不影响本次使用
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_kIndexCache, jsonEncode(docsRaw));
          } catch (_) {}
          return docs;
        }
      }
    } catch (_) {
      // 网络层失败：落到下面的离线回退
    }
    final cached = await _loadCachedIndex();
    if (cached != null) {
      _index = cached;
      return cached;
    }
    throw WikiException('知识库加载失败，请检查网络后重试');
  }

  Future<List<WikiDoc>?> _loadCachedIndex() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kIndexCache);
      if (raw == null) return null;
      final list = jsonDecode(raw);
      if (list is! List) return null;
      return list
          .whereType<Map>()
          .map((d) => WikiDoc.fromJson(Map<String, dynamic>.from(d)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// 拉 Wiki 构建产物里的导航/元信息。失败回退落盘缓存；再失败用索引合成
  /// 一份最小 manifest（只有一级栏目），保证页面功能不因新端点缺失而退化。
  Future<WikiManifest> loadManifest({bool force = false}) async {
    if (!force && _manifest != null) return _manifest!;
    if (_manifestLoading != null) return _manifestLoading!;
    final future = _fetchManifest();
    _manifestLoading = future;
    try {
      return await future;
    } finally {
      if (identical(_manifestLoading, future)) _manifestLoading = null;
    }
  }

  Future<WikiManifest> _fetchManifest() async {
    try {
      final res = await _publicDio.get<dynamic>(ApiConstants.wikiManifest);
      if (res.statusCode == 200) {
        Map<String, dynamic>? json;
        final raw = res.data;
        if (raw is Map) {
          json = Map<String, dynamic>.from(raw);
        } else if (raw is String) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) json = Map<String, dynamic>.from(decoded);
          } catch (_) {}
        }
        if (json != null) {
          final manifest = WikiManifest.fromJson(json);
          if (!manifest.isEmpty) {
            _manifest = manifest;
            unawaited(_cacheManifest(jsonEncode(json)));
            return manifest;
          }
        }
      }
    } catch (_) {
      // 新端点可能尚未部署：走缓存 / 索引回退
    }
    final cached = await _loadCachedManifest();
    if (cached != null) {
      _manifest = cached;
      return cached;
    }
    List<WikiDoc> docs;
    try {
      docs = await loadIndex();
    } catch (_) {
      docs = const [];
    }
    final fallback = WikiManifest.fromIndex(docs);
    _manifest = fallback;
    return fallback;
  }

  Future<void> _cacheManifest(String raw) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kManifestCache, raw);
    } catch (_) {}
  }

  Future<WikiManifest?> _loadCachedManifest() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kManifestCache);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final manifest = WikiManifest.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      return manifest.isEmpty ? null : manifest;
    } catch (_) {
      return null;
    }
  }

  /// 当前已加载的 manifest（可能尚未加载，或仍是索引合成的兜底版）。
  WikiManifest? get manifestSnapshot => _manifest;

  /// 同步查页面元信息（manifest 优先，索引兜底）。
  WikiPageMeta? pageMeta(String path) {
    final normalized = normalizeWikiPath(path);
    final fromManifest = _manifest?.page(normalized);
    if (fromManifest != null && fromManifest.title.isNotEmpty) {
      return fromManifest;
    }
    final docs = _index;
    if (docs == null) return fromManifest;
    for (final d in docs) {
      if (!d.hasAnchor && d.pagePath == normalized) {
        return WikiPageMeta(
          path: normalized,
          title: d.title,
          tags: d.tags,
          description: fromManifest?.description ?? '',
          owners: fromManifest?.owners ?? const [],
          updated: fromManifest?.updated ?? '',
          sourceDir: fromManifest?.sourceDir,
        );
      }
    }
    return fromManifest;
  }

  /// 相对地址的基准目录：manifest 有精确 sourceDir 时只用它，否则退回
  /// 「父目录 / 页面目录」两个候选（老版本后端没有 manifest）。
  List<String> sourceDirCandidates(String path) {
    final dir = _manifest?.page(path)?.sourceDir;
    if (dir != null) return [dir];
    return wikiSourceDirCandidates(path);
  }

  /// 按导航顺序取当前页的上一篇 / 下一篇。
  WikiNeighbors neighbors(String path) {
    final normalized = normalizeWikiPath(path);
    final ordered = _orderedPageMetas();
    final i = ordered.indexWhere((m) => m.path == normalized);
    if (i == -1) return const WikiNeighbors();
    return WikiNeighbors(
      previous: i > 0 ? ordered[i - 1] : null,
      next: i + 1 < ordered.length ? ordered[i + 1] : null,
    );
  }

  List<WikiPageMeta> _orderedPageMetas() {
    final fromManifest = _manifest?.orderedPages;
    if (fromManifest != null && fromManifest.isNotEmpty) return fromManifest;
    final docs = _index ?? const <WikiDoc>[];
    return [
      for (final d in docs)
        if (d.isListable && !d.hasAnchor)
          WikiPageMeta(path: d.pagePath, title: d.title, tags: d.tags),
    ];
  }

  /// 拉页面 Markdown 源（仓库 docs/ 原文，服务端本地副本直出）。
  /// 网络失败回退落盘缓存；都没有才抛 [WikiException]。
  Future<WikiSource> loadSource(String path) async {
    final safe = sanitizeWikiPath(path);
    if (safe == null) throw WikiException('页面地址不正确');
    var hadNetworkError = true;
    try {
      final res = await _client.get<String>(
        ApiConstants.wikiSource,
        queryParameters: {'path': safe},
      );
      final md = res.raw is String ? res.raw as String : res.data;
      if (res.statusCode == 200 && md is String && md.isNotEmpty) {
        // 等待落盘完成：页面小，代价可忽略；离线回退的语义因此是确定性的
        await _cacheSource(safe, md);
        return WikiSource(markdown: md, offline: false);
      }
      // 页面确实不存在：即使有缓存也不该用旧内容冒充
      if (res.statusCode == 404) {
        throw WikiException('页面不存在或已移动');
      }
      hadNetworkError = false;
    } on WikiException {
      rethrow;
    } catch (_) {
      // 网络层失败：落到下面的离线回退
    }
    final cached = await _loadCachedSource(safe);
    if (cached != null) {
      return WikiSource(markdown: cached, offline: true);
    }
    throw WikiException(hadNetworkError ? '页面加载失败，请检查网络后重试' : '页面加载失败，请稍后重试');
  }

  // ===== 页面源缓存（LRU，落盘最近 8 篇）=====

  Future<void> _cacheSource(String path, String md) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_kSourceCachePrefix${_pathKey(path)}', md);
      final list = prefs.getStringList(_kSourceCacheList) ?? <String>[];
      final key = _pathKey(path);
      list
        ..remove(key)
        ..insert(0, key);
      while (list.length > _maxSourceCache) {
        await prefs.remove('$_kSourceCachePrefix${list.removeLast()}');
      }
      await prefs.setStringList(_kSourceCacheList, list);
    } catch (_) {}
  }

  Future<String?> _loadCachedSource(String path) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('$_kSourceCachePrefix${_pathKey(path)}');
    } catch (_) {
      return null;
    }
  }

  /// 路径只允许小写字母数字与 /-_，用作缓存键安全且天然防目录穿越。
  String _pathKey(String path) => path.replaceAll('/', '_');

  /// 客户端侧的路径白名单（与服务端同一规则）：非法返回 null。
  /// 防御纵深：不依赖服务端唯一防线。公开给阅读器解析站内链接时复用。
  static String? sanitizeWikiPath(String raw) {
    var path = raw.trim();
    if (path.isEmpty) return null;
    if (path.startsWith('/')) path = path.substring(1);
    if (path.contains('..') ||
        path.contains('\\') ||
        path.contains('?') ||
        path.contains('#')) {
      return null;
    }
    final ok = RegExp(r'^[a-z0-9][a-z0-9/_\-]*$').hasMatch(path);
    if (!ok) return null;
    // MkDocs 目录式 URL：一律归一成尾斜杠目录
    if (!path.endsWith('/')) path = '$path/';
    return path;
  }

  /// 索引里是否存在该页面。阅读器用它消歧 Markdown 源相对地址的两个基准
  /// 目录候选（普通页面 vs 目录首页）。索引不可用（断网且无缓存）时返回
  /// false，调用方回退到页面 URL 基准，行为与旧版一致。
  Future<bool> hasPage(String path) async {
    final normalized = sanitizeWikiPath(path);
    if (normalized == null) return false;
    List<WikiDoc> docs;
    try {
      docs = await loadIndex();
    } catch (_) {
      return false;
    }
    return docs.any((d) => d.pagePath == normalized);
  }

  // ===== 最近浏览 =====

  Future<void> touchRecent(String path, String title) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // recents() 在无缓存时会返回空列表，这里必须复制成可增长列表，
      // 否则 removeWhere/insert 会抛 UnsupportedError，最近浏览永远写不进去。
      final list = List<WikiRecent>.of(await recents());
      list
        ..removeWhere((e) => e.path == path)
        ..insert(
          0,
          WikiRecent(
            path: path,
            title: title,
            ts: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      await prefs.setString(
        _kRecent,
        jsonEncode(list.take(_maxRecent).map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<WikiRecent>> recents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kRecent);
      if (raw == null) return <WikiRecent>[];
      final list = jsonDecode(raw);
      if (list is! List) return <WikiRecent>[];
      return list
          .whereType<Map>()
          .map((e) => WikiRecent.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return <WikiRecent>[];
    }
  }
}

/// 最近浏览的一条。
class WikiRecent {
  const WikiRecent({required this.path, required this.title, required this.ts});

  factory WikiRecent.fromJson(Map<String, dynamic> json) => WikiRecent(
    path: json['p']?.toString() ?? '',
    title: json['t']?.toString() ?? '',
    ts: int.tryParse(json['ts']?.toString() ?? '') ?? 0,
  );

  final String path;
  final String title;
  final int ts;

  Map<String, dynamic> toJson() => {'p': path, 't': title, 'ts': ts};
}
