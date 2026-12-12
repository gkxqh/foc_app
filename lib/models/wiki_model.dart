/// Wiki 知识库模型（2.1）。
///
/// 数据源是 MkDocs（Material）构建产物里的 `search/search_index.json`：
/// `docs` 数组按导航顺序排列，每项含 location（页面路径，可带 #小节锚点）、
/// title、text（该小节的正文 HTML 片段，可能为空）与 tags。
/// 页面标题与正文里夹着零宽空格（\u200b，MkDocs 中文分词标记），展示与
/// 检索前一律剥掉。
library;

import 'package:flutter/material.dart';

/// 栏目元信息：App 里硬编码——栏目名与图标是产品呈现，不随 wiki 改版自动变。
/// [prefixes] 允许多个路径前缀归入同一栏目（关于与共建 = intro + reading-path + contribute）。
class WikiSectionMeta {
  const WikiSectionMeta({
    required this.prefixes,
    required this.zh,
    required this.en,
    required this.icon,
  });

  final List<String> prefixes;
  final String zh;
  final String en;
  final IconData icon;

  bool containsLocation(String location) {
    final seg = location.split('/').first;
    return prefixes.contains(seg);
  }
}

/// 隐藏的路径前缀：标签索引页（tags/）与站内锚点条目（#…），不进栏目也不进检索。
const List<String> _hiddenPrefixes = ['tags', '#'];

const List<WikiSectionMeta> wikiSections = [
  WikiSectionMeta(
    prefixes: ['handbook'],
    zh: '硬件与维修',
    en: 'HARDWARE',
    icon: Icons.build_outlined,
  ),
  WikiSectionMeta(
    prefixes: ['network'],
    zh: '网络与连接',
    en: 'NETWORK',
    icon: Icons.lan_outlined,
  ),
  WikiSectionMeta(
    prefixes: ['software'],
    zh: '数字生活与效率',
    en: 'SOFTWARE',
    icon: Icons.desktop_windows_outlined,
  ),
  WikiSectionMeta(
    prefixes: ['development'],
    zh: '开发与折腾',
    en: 'DEVELOPMENT',
    icon: Icons.terminal,
  ),
  WikiSectionMeta(
    prefixes: ['intro', 'reading-path', 'contribute'],
    zh: '关于与共建',
    en: 'ABOUT',
    icon: Icons.forum_outlined,
  ),
];

/// 故障速查的页面路径（handbook 栏目首页），首页的直达卡用。
const String wikiQuickRefPath = 'handbook/';

/// 索引里的一条文档（可能是整页，也可能是页内小节锚点）。
class WikiDoc {
  const WikiDoc({
    required this.location,
    required this.title,
    this.text = '',
    this.tags = const [],
  });

  factory WikiDoc.fromJson(Map<String, dynamic> json) => WikiDoc(
    location: _stripZwsp(json['location']?.toString() ?? ''),
    title: _stripZwsp(json['title']?.toString() ?? '').trim(),
    text: _stripZwsp(json['text']?.toString() ?? ''),
    tags:
        (json['tags'] as List?)
            ?.map((t) => _stripZwsp(t.toString()))
            .toList() ??
        const [],
  );

  final String location;
  final String title;
  final String text;
  final List<String> tags;

  /// 是否带页内锚点（handbook/x/#section）
  bool get hasAnchor => location.contains('#');

  /// 去掉锚点后的页面路径（handbook/x/#section → handbook/x/）
  String get pagePath {
    final i = location.indexOf('#');
    final base = i == -1 ? location : location.substring(0, i);
    return base.isEmpty ? '' : base;
  }

  /// 归属栏目（不在任何栏目 / 属隐藏前缀 → null）
  WikiSectionMeta? get section {
    if (_isHidden) return null;
    for (final meta in wikiSections) {
      if (meta.containsLocation(location)) return meta;
    }
    return null;
  }

  bool get _isHidden =>
      _hiddenPrefixes.any((p) => location.startsWith('$p/') || location == p) ||
      location.startsWith('#') ||
      location.isEmpty;

  /// 是否该进栏目列表 / 检索范围
  bool get isListable => !_isHidden && title.isNotEmpty;
}

/// 检索结果：命中文档 + 摘要（去掉 HTML 标签后按命中位置截窗）。
class WikiSearchHit {
  const WikiSearchHit({
    required this.doc,
    required this.snippet,
    required this.rank,
    this.order = 0,
  });

  final WikiDoc doc;
  final String snippet;

  /// 0 标题命中 / 1 标签命中 / 2 正文命中，越小越靠前
  final int rank;

  /// 索引中的原始位置，用于同 rank 的稳定排序。
  final int order;
}

/// 把检索词跑一遍索引。空查询返回空。title/tags/text 命中给不同 rank，
/// 同 rank 按索引原序（即导航顺序）排序——Dart 的 sort 不稳定，所以显式
/// 把 [WikiSearchHit.order] 作为次级键。
List<WikiSearchHit> searchWikiDocs(List<WikiDoc> docs, String rawQuery) {
  final query = _stripZwsp(rawQuery).trim().toLowerCase();
  if (query.isEmpty) return const [];
  final hits = <WikiSearchHit>[];
  for (var i = 0; i < docs.length; i++) {
    final doc = docs[i];
    if (!doc.isListable) continue;
    final title = doc.title.toLowerCase();
    final text = _stripHtml(doc.text);
    int rank = -1;
    String snippet = '';
    if (title.contains(query)) {
      rank = 0;
      snippet = text.isEmpty ? doc.title : text;
    } else if (doc.tags.any((t) => t.toLowerCase().contains(query))) {
      rank = 1;
      snippet = text.isEmpty ? doc.title : text;
    } else if (text.toLowerCase().contains(query)) {
      rank = 2;
      snippet = _window(text, query);
    }
    if (rank != -1) {
      hits.add(WikiSearchHit(doc: doc, snippet: snippet, rank: rank, order: i));
    }
  }
  hits.sort((a, b) {
    final byRank = a.rank.compareTo(b.rank);
    return byRank != 0 ? byRank : a.order.compareTo(b.order);
  });
  return hits.take(50).toList();
}

/// 检索结果按页面分组后的一项：页面 + 命中该页的小节。
///
/// 索引里的每个小节都是独立条目；直接在 UI 逐条展示会让同一个页面重复出现
/// 很多次（例如「蓝屏」在 windows-stop-errors 里命中 8 条）。分组后页面只
/// 出现一次，小节作为「跳到哪一节」的入口。
class WikiSearchSection {
  const WikiSearchSection({required this.doc, required this.rank});

  final WikiDoc doc;
  final int rank;
}

class WikiSearchGroup {
  const WikiSearchGroup({
    required this.page,
    required this.rank,
    required this.order,
    required this.snippet,
    required this.sections,
  });

  final WikiDoc page;
  final int rank;
  final int order;
  final String snippet;
  final List<WikiSearchSection> sections;
}

class WikiSearchResult {
  const WikiSearchResult({
    required this.groups,
    required this.totalGroups,
    required this.totalHits,
    this.limit = 50,
  });

  final List<WikiSearchGroup> groups;
  final int totalGroups;
  final int totalHits;
  final int limit;

  bool get truncated => totalGroups > groups.length;
}

/// 按页面聚合检索结果。页面本身与它的小节命中合并成一条，rank 取最小，
/// 组内按索引顺序保留小节；同 rank 的页面按首次命中位置排序。
WikiSearchResult searchWikiGroups(List<WikiDoc> docs, String rawQuery) {
  final query = _stripZwsp(rawQuery).trim().toLowerCase();
  if (query.isEmpty) {
    return const WikiSearchResult(groups: [], totalGroups: 0, totalHits: 0);
  }

  final pages = <String, WikiDoc>{};
  for (final doc in docs) {
    if (!doc.isListable || doc.hasAnchor) continue;
    pages[doc.pagePath] = doc;
  }

  final grouped = <String, List<WikiSearchHit>>{};
  var totalHits = 0;
  for (var i = 0; i < docs.length; i++) {
    final doc = docs[i];
    if (!doc.isListable) continue;
    final title = doc.title.toLowerCase();
    final text = _stripHtml(doc.text);
    int rank;
    String snippet;
    if (title.contains(query)) {
      rank = 0;
      snippet = text.isEmpty ? doc.title : text;
    } else if (doc.tags.any((t) => t.toLowerCase().contains(query))) {
      rank = 1;
      snippet = text.isEmpty ? doc.title : text;
    } else if (text.toLowerCase().contains(query)) {
      rank = 2;
      snippet = _window(text, query);
    } else {
      continue;
    }
    totalHits += 1;
    grouped
        .putIfAbsent(doc.pagePath, () => <WikiSearchHit>[])
        .add(WikiSearchHit(doc: doc, snippet: snippet, rank: rank, order: i));
  }

  final groups = <WikiSearchGroup>[];
  grouped.forEach((pagePath, hits) {
    final page =
        pages[pagePath] ??
        WikiDoc(
          location: pagePath,
          title: pagePath.isEmpty ? '未命名页面' : pagePath,
        );
    final pageHits = hits.where((h) => !h.doc.hasAnchor).toList();
    final sectionHits = hits.where((h) => h.doc.hasAnchor).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final rank = hits.map((h) => h.rank).reduce((a, b) => a < b ? a : b);
    final order = hits.map((h) => h.order).reduce((a, b) => a < b ? a : b);
    final withText = (pageHits.isNotEmpty ? pageHits : sectionHits)
        .where((h) => h.snippet.isNotEmpty)
        .toList();
    final snippet = withText.isEmpty ? '' : withText.first.snippet;
    groups.add(
      WikiSearchGroup(
        page: page,
        rank: rank,
        order: order,
        snippet: snippet,
        sections: [
          for (final h in sectionHits)
            WikiSearchSection(doc: h.doc, rank: h.rank),
        ],
      ),
    );
  });

  groups.sort((a, b) {
    final byRank = a.rank.compareTo(b.rank);
    return byRank != 0 ? byRank : a.order.compareTo(b.order);
  });
  return WikiSearchResult(
    groups: groups.take(50).toList(),
    totalGroups: groups.length,
    totalHits: totalHits,
  );
}

/// 某栏目下的页面清单：只取无锚点的整页，按索引原序（导航顺序）。
List<WikiDoc> docsOfSection(List<WikiDoc> docs, WikiSectionMeta meta) => docs
    .where(
      (d) => d.isListable && !d.hasAnchor && meta.containsLocation(d.location),
    )
    .toList();

/// 全部标签，按被引用文档数降序。
List<MapEntry<String, int>> collectWikiTags(List<WikiDoc> docs) {
  final counts = <String, int>{};
  for (final d in docs) {
    if (!d.isListable || d.hasAnchor) continue;
    for (final t in d.tags) {
      if (t.isEmpty) continue;
      counts[t] = (counts[t] ?? 0) + 1;
    }
  }
  final entries = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return entries;
}

/// 打了某标签的页面清单（整页，导航顺序）。
List<WikiDoc> docsOfTag(List<WikiDoc> docs, String tag) => docs
    .where((d) => d.isListable && !d.hasAnchor && d.tags.contains(tag))
    .toList();

/// 某页面路径下的全部条目（页面本身 + 小节锚点），检索命中列表分组展示用。
List<WikiDoc> docsOfPage(List<WikiDoc> docs, String pagePath) {
  final base = pagePath.endsWith('/') ? pagePath : '$pagePath/';
  return docs
      .where((d) => d.location == pagePath || d.location.startsWith(base))
      .where(
        (d) => d.location.split('#').first == base || d.location == pagePath,
      )
      .toList();
}

/// 去掉零宽空格与首尾空白。
String _stripZwsp(String s) => s.replaceAll('\u200b', '');

/// 列表页用的一句话摘要：索引小节正文去 HTML 后截断。
String wikiDocSummary(WikiDoc doc, {int max = 90}) {
  final text = _stripHtml(doc.text);
  if (text.length <= max) return text;
  return '${text.substring(0, max)}…';
}

/// 去掉 HTML 标签、折叠空白，得到纯文本。
String _stripHtml(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// 在纯文本里定位命中位置，截取前后各约 40 字符的窗口，标注命中段。
String _window(String text, String lowerQuery) {
  final lower = text.toLowerCase();
  final i = lower.indexOf(lowerQuery);
  if (i == -1) return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  final start = (i - 40).clamp(0, text.length);
  final end = (i + lowerQuery.length + 40).clamp(0, text.length);
  final head = start > 0 ? '…' : '';
  final tail = end < text.length ? '…' : '';
  return '$head${text.substring(start, end)}$tail';
}

/// ===== Markdown 源预处理（2.1 服务端源方案）=====
///
/// 阅读器吃仓库 docs/ 的原始 Markdown（经 focapi getSource 代理）。
/// MkDocs 的三个特性需要在渲染前转换。

/// 拆出文件头的 YAML front matter（--- ... ---）。
///
/// Wiki 只用 `title / description / tags / owners / updated` 这几个简单字段，
/// 不引入完整 YAML 依赖；列表值按「key:」后续的「  - item」行收集。
({Map<String, dynamic> data, String body}) splitWikiFrontMatter(String md) {
  if (!md.startsWith('---')) return (data: const {}, body: md);
  final lines = md.split('\n');
  var end = -1;
  for (var i = 1; i < lines.length; i++) {
    final t = lines[i].trim();
    if (t == '---' || t == '...') {
      end = i;
      break;
    }
  }
  if (end == -1) return (data: const {}, body: md);

  final data = <String, dynamic>{};
  String? listKey;
  for (var i = 1; i < end; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    if (trimmed.startsWith('- ') && listKey != null) {
      (data[listKey] as List<String>).add(
        _unquote(trimmed.substring(2).trim()),
      );
      continue;
    }
    final m = RegExp(r'^([A-Za-z0-9_-]+):\s*(.*)$').firstMatch(trimmed);
    if (m == null) continue;
    final key = m.group(1)!;
    final value = m.group(2)!.trim();
    if (value.isEmpty) {
      data[key] = <String>[];
      listKey = key;
    } else if (value.startsWith('[') && value.endsWith(']')) {
      data[key] = value
          .substring(1, value.length - 1)
          .split(',')
          .map((e) => _unquote(e.trim()))
          .where((e) => e.isNotEmpty)
          .toList();
      listKey = null;
    } else {
      data[key] = _unquote(value);
      listKey = null;
    }
  }
  return (data: data, body: lines.skip(end + 1).join('\n').trimLeft());
}

String _unquote(String s) {
  if (s.length >= 2 &&
      ((s.startsWith('"') && s.endsWith('"')) ||
          (s.startsWith("'") && s.endsWith("'")))) {
    return s.substring(1, s.length - 1);
  }
  return s;
}

/// 剥掉文件头的 YAML front matter（--- ... ---）。
String stripWikiFrontMatter(String md) => splitWikiFrontMatter(md).body;

/// 把 MkDocs 提示块转成 Markdown 引用（flutter_markdown 不认识 `!!!`）：
///
///     !!! note "标题"
///         内容行
///
/// → `> **标题**` + `> 内容行`。无标题时用类型名。缩进 4 空格的连续行
/// （含空行）是提示块的内容体。
String convertWikiAdmonitions(String md) {
  final lines = md.split('\n');
  final out = <String>[];
  var i = 0;
  final header = RegExp(r'^!!!\s+(\w+)(?:\s+"([^"]*)")?\s*$');
  final bodyLine = RegExp(r'^ {4}(.*)$');
  while (i < lines.length) {
    final m = header.firstMatch(lines[i]);
    if (m == null) {
      out.add(lines[i]);
      i += 1;
      continue;
    }
    final title = (m.group(2)?.isNotEmpty ?? false)
        ? m.group(2)!
        : _admonitionTypeName(m.group(1)!);
    out.add('> **$title**');
    i += 1;
    while (i < lines.length) {
      final bm = bodyLine.firstMatch(lines[i]);
      if (bm == null) {
        // 块内空行：仅当下一行仍是缩进体时才视为提示块的一部分
        if (lines[i].isEmpty &&
            i + 1 < lines.length &&
            bodyLine.hasMatch(lines[i + 1])) {
          out.add('>');
          i += 1;
          continue;
        }
        break;
      }
      final content = bm.group(1)!;
      out.add(content.isEmpty ? '>' : '> $content');
      i += 1;
    }
    out.add('');
  }
  return out.join('\n');
}

String _admonitionTypeName(String type) => switch (type) {
  'note' => 'Note',
  'tip' => 'Tip',
  'warning' => 'Warning',
  'danger' => 'Danger',
  'info' => 'Info',
  'example' => 'Example',
  'question' => 'FAQ',
  _ => type,
};

/// 去掉 attr_list 语法残留（`{ .md-button }`、`{ .fy-stage-heading }`、
/// `{ #id }`）。flutter_markdown 不认 attr_list，不剥掉会把花括号当正文显示。
/// 只处理行尾、且花括号内含 `.`/`#` 的块，避免误伤普通文本里的 `{1, 2}`。
String stripWikiAttrList(String md) {
  final out = <String>[];
  var inFence = false;
  for (final line in md.split('\n')) {
    final t = line.trimLeft();
    if (t.startsWith('```') || t.startsWith('~~~')) {
      inFence = !inFence;
      out.add(line);
      continue;
    }
    if (inFence) {
      out.add(line);
      continue;
    }
    out.add(line.replaceFirst(RegExp(r'\s*\{(?=[^{}]*[.#])[^{}]*\}\s*$'), ''));
  }
  return out.join('\n');
}

/// 一页 Wiki 的完整预处理链。
String prepareWikiMarkdown(String md) =>
    stripWikiAttrList(convertWikiAdmonitions(stripWikiFrontMatter(md)));

/// Markdown 里相对地址（图片、站内链接）的基准目录候选，带尾斜杠。
///
/// 相对地址以**源文件目录**为基准，而 MkDocs 的页面 URL 并不总等于它：
///   docs/a/b.md     → /a/b/   源目录 a/（URL 比源目录深一层）
///   docs/a/index.md → /a/     源目录 a/（两者相同）
/// 仅凭页面路径分不清是哪种布局，所以按「父目录优先、页面目录兜底」返回两个
/// 候选；调用方用索引存在性（链接）或加载结果（图片）择一。
List<String> wikiSourceDirCandidates(String pagePath) {
  final page = pagePath.isEmpty || pagePath.endsWith('/')
      ? pagePath
      : '$pagePath/';
  final trimmed = page.endsWith('/')
      ? page.substring(0, page.length - 1)
      : page;
  final slash = trimmed.lastIndexOf('/');
  final parent = slash == -1 ? '' : trimmed.substring(0, slash + 1);
  return parent == page ? [page] : [parent, page];
}

/// 页面路径归一：非空路径统一补尾斜杠（MkDocs 目录式 URL）。
String normalizeWikiPath(String raw) {
  final p = raw.trim();
  if (p.isEmpty) return '';
  return p.endsWith('/') ? p : '$p/';
}

/// 一页 Wiki 的元信息。`sourceDir` 为 null 表示未知（索引回退），
/// 空字符串表示站点根目录（root 页面）。
class WikiPageMeta {
  const WikiPageMeta({
    required this.path,
    required this.title,
    this.description = '',
    this.tags = const [],
    this.owners = const [],
    this.updated = '',
    this.sourceDir,
    this.sourceFile,
  });

  factory WikiPageMeta.fromJson(String path, Map<String, dynamic> json) =>
      WikiPageMeta(
        path: normalizeWikiPath(path),
        title: _stripZwsp(json['title']?.toString() ?? '').trim(),
        description: _stripZwsp(json['description']?.toString() ?? '').trim(),
        tags:
            (json['tags'] as List?)
                ?.map((t) => _stripZwsp(t.toString()))
                .where((t) => t.isNotEmpty)
                .toList() ??
            const [],
        owners:
            (json['owners'] as List?)
                ?.map((t) => _stripZwsp(t.toString()))
                .where((t) => t.isNotEmpty)
                .toList() ??
            const [],
        updated: json['updated']?.toString() ?? '',
        sourceDir: json.containsKey('sourceDir')
            ? (json['sourceDir']?.toString() ?? '')
            : null,
        sourceFile: json['sourceFile']?.toString(),
      );

  /// 从 Markdown front matter 解析元信息；sourceDir 未知。
  factory WikiPageMeta.fromMarkdown(String path, String md) {
    final fm = splitWikiFrontMatter(md).data;
    List<String> strings(String key) =>
        (fm[key] as List?)
            ?.map((e) => _stripZwsp(e.toString()).trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const [];
    return WikiPageMeta(
      path: normalizeWikiPath(path),
      title: _stripZwsp(fm['title']?.toString() ?? '').trim(),
      description: _stripZwsp(fm['description']?.toString() ?? '').trim(),
      tags: strings('tags'),
      owners: strings('owners'),
      updated: fm['updated']?.toString() ?? '',
    );
  }

  final String path;
  final String title;
  final String description;
  final List<String> tags;
  final List<String> owners;
  final String updated;

  /// Markdown 源目录；用于解析正文里的相对图片/链接。
  final String? sourceDir;

  /// 仓库内源文件相对路径（如 handbook/x.md），用于「编辑此页」。
  final String? sourceFile;
}

/// manifest 里的一个导航节点：页面（path）、外链（url）或分组（children）。
class WikiNavNode {
  const WikiNavNode({
    required this.title,
    this.path,
    this.url,
    this.children = const [],
  });

  factory WikiNavNode.fromJson(Map<String, dynamic> json) => WikiNavNode(
    title: _stripZwsp(json['title']?.toString() ?? '').trim(),
    path: json['path'] == null
        ? null
        : normalizeWikiPath(json['path'].toString()),
    url: json['url']?.toString(),
    children:
        (json['children'] as List?)
            ?.whereType<Map>()
            .map((e) => WikiNavNode.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        const [],
  );

  final String title;
  final String? path;
  final String? url;
  final List<WikiNavNode> children;

  bool get isExternal => url != null && url!.isNotEmpty;
  bool get isPage => path != null && path!.isNotEmpty;
  bool get isGroup => children.isNotEmpty;

  /// 深度优先展开所有页面节点。
  List<WikiNavNode> flattenPages() {
    final out = <WikiNavNode>[];
    for (final node in children) {
      if (node.isPage && !node.isExternal) out.add(node);
      out.addAll(node.flattenPages());
    }
    if (isPage && !isExternal) out.insert(0, this);
    return out;
  }
}

/// Wiki 构建产物 `wiki_manifest.json`：导航树 + 页面元信息。
///
/// 由 MkDocs 的 `on_post_build` 钩子生成，与站点同批发布；App 拿不到时用
/// 索引合成一份最小 manifest 兜底（导航只有一级栏目，没有分组/更新时间）。
class WikiManifest {
  const WikiManifest({
    required this.pages,
    required this.nav,
    this.generated = '',
    this.sourceSha = '',
  });

  factory WikiManifest.fromJson(Map<String, dynamic> json) {
    final pages = <String, WikiPageMeta>{};
    final rawPages = json['pages'];
    if (rawPages is Map) {
      rawPages.forEach((key, value) {
        if (value is Map) {
          final path = normalizeWikiPath(key.toString());
          pages[path] = WikiPageMeta.fromJson(
            path,
            Map<String, dynamic>.from(value),
          );
        }
      });
    }
    final nav =
        (json['nav'] as List?)
            ?.whereType<Map>()
            .map((e) => WikiNavNode.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        const <WikiNavNode>[];
    return WikiManifest(
      pages: pages,
      nav: nav,
      generated: json['generated']?.toString() ?? '',
      sourceSha: json['sourceSha']?.toString() ?? '',
    );
  }

  /// 用搜索索引合成的最小 manifest：只有一级栏目和页面标题/标签。
  factory WikiManifest.fromIndex(List<WikiDoc> docs) {
    final pages = <String, WikiPageMeta>{};
    for (final d in docs) {
      if (!d.isListable || d.hasAnchor) continue;
      pages[d.pagePath] = WikiPageMeta(
        path: d.pagePath,
        title: d.title,
        tags: d.tags,
      );
    }
    final nav = <WikiNavNode>[];
    for (final meta in wikiSections) {
      final sectionDocs = docs
          .where(
            (d) =>
                d.isListable &&
                !d.hasAnchor &&
                meta.containsLocation(d.location),
          )
          .toList();
      if (sectionDocs.isEmpty) continue;
      final byPath = {for (final d in sectionDocs) d.pagePath: d};
      final specs = wikiFallbackGroups[meta.en] ?? const <WikiGroupSpec>[];
      final inGroups = <String>{for (final spec in specs) ...spec.paths};
      final children = <WikiNavNode>[
        for (final d in sectionDocs)
          if (!inGroups.contains(d.pagePath))
            WikiNavNode(title: d.title, path: d.pagePath),
      ];
      for (final spec in specs) {
        final nodes = [
          for (final path in spec.paths)
            if (byPath[path] != null)
              WikiNavNode(title: byPath[path]!.title, path: path),
        ];
        if (nodes.isNotEmpty) {
          children.add(WikiNavNode(title: spec.title, children: nodes));
        }
      }
      if (meta.en == 'ABOUT') {
        children.add(
          const WikiNavNode(title: '进入论坛', url: 'https://forum.feiyang.ac.cn'),
        );
      }
      nav.add(WikiNavNode(title: meta.zh, children: children));
    }
    return WikiManifest(pages: pages, nav: nav);
  }

  final Map<String, WikiPageMeta> pages;
  final List<WikiNavNode> nav;
  final String generated;
  final String sourceSha;

  bool get isEmpty => pages.isEmpty && nav.isEmpty;

  WikiPageMeta? page(String path) => pages[normalizeWikiPath(path)];

  WikiNavNode? section(String title) {
    for (final node in nav) {
      if (node.title == title) return node;
    }
    return null;
  }

  /// 按导航顺序展开的全部整页（不含外链与 tags/）。
  List<WikiPageMeta> get orderedPages {
    final out = <WikiPageMeta>[];
    final seen = <String>{};
    for (final section in nav) {
      for (final node in section.flattenPages()) {
        final path = node.path;
        if (path == null || path.isEmpty || path == 'tags/') continue;
        if (!seen.add(path)) continue;
        final meta = pages[path];
        if (meta != null) out.add(meta);
      }
    }
    return out;
  }
}

/// 一级栏目下的二级分组（manifest 不可用时的兜底，与 mkdocs.yml 对齐）。
class WikiGroupSpec {
  const WikiGroupSpec(this.title, this.paths);

  final String title;
  final List<String> paths;
}

const Map<String, List<WikiGroupSpec>> wikiFallbackGroups = {
  'HARDWARE': [
    WikiGroupSpec('日常保养与故障处理', [
      'handbook/daily-care/',
      'handbook/liquid-spill/',
      'handbook/windows-stop-errors/',
    ]),
    WikiGroupSpec('硬件与存储', [
      'handbook/computing-basics/',
      'handbook/hardware-components/',
      'handbook/peripherals-and-display/',
      'handbook/disk-structure/',
      'handbook/file-systems-partitions/',
      'handbook/storage-formats-and-usb/',
    ]),
    WikiGroupSpec('启动与引导', [
      'handbook/startup/',
      'handbook/firmware-and-boot/',
      'handbook/power-states-uefi/',
    ]),
    WikiGroupSpec('拆装与检测', [
      'handbook/laptop-disassembly/',
      'handbook/laptop-cleaning-reassembly/',
      'handbook/repair-media-and-storage-tools/',
      'handbook/diagnostics-and-stress-tools/',
    ]),
  ],
  'SOFTWARE': [
    WikiGroupSpec('安装与迁移系统', [
      'software/windows-installation-basics/',
      'software/windows-installation-and-migration/',
      'software/dual-boot-virtualization/',
      'software/mac-recovery-bootcamp/',
    ]),
    WikiGroupSpec('软件与效率', [
      'software/maintenance-and-shortcuts/',
      'software/macos-basics/',
      'software/macos-shortcuts/',
      'software/macos-from-windows/',
      'software/file-compression/',
      'software/software-installation-history/',
      'software/repairing-apps/',
    ]),
  ],
};

/// 正文里的一个标题。key 绑定到自定义 Markdown builder，用于 TOC 跳转。
class WikiHeading {
  const WikiHeading({
    required this.level,
    required this.title,
    required this.index,
    required this.key,
  });

  final int level;
  final String title;
  final int index;
  final GlobalKey key;

  String get normalized => normalizeWikiHeadingTitle(title);
}

/// 归一化标题文本，用于 TOC / 检索命中与渲染后的标题匹配。
String normalizeWikiHeadingTitle(String s) =>
    s.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// 从预处理后的 Markdown 提取 ATX 标题（忽略代码块）。
List<WikiHeading> parseWikiHeadings(String md) {
  final out = <WikiHeading>[];
  final counts = <int, int>{};
  var inFence = false;
  for (final line in md.split('\n')) {
    final t = line.trimLeft();
    if (t.startsWith('```') || t.startsWith('~~~')) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    final m = RegExp(r'^(#{1,6})\s+(.+?)\s*$').firstMatch(line);
    if (m == null) continue;
    var title = m.group(2)!.trim();
    title = title.replaceFirst(RegExp(r'\s+#+\s*$'), '').trim();
    if (title.isEmpty) continue;
    final level = m.group(1)!.length;
    final nth = counts[level] = (counts[level] ?? 0) + 1;
    out.add(
      WikiHeading(
        level: level,
        title: title,
        index: out.length,
        key: GlobalKey(debugLabel: 'wiki-h$level-$nth'),
      ),
    );
  }
  return out;
}
