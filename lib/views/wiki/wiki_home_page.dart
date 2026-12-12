import 'dart:async';

import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_deep_link.dart';
import '../../services/wiki_service.dart';
import 'wiki_navigation.dart';
import 'wiki_reading_path_page.dart';
import 'wiki_section_page.dart';
import 'wiki_tags_page.dart';
import 'wiki_widgets.dart';

/// Wiki 知识库首页（2.1）：检索顶置，栏目 + 阅读路径 + 标签 + 最近浏览。
/// 数据是全站只读公开内容，不进登录墙；索引与 manifest 落盘，离线可搜。
class WikiHomePage extends StatefulWidget {
  const WikiHomePage({super.key});

  @override
  State<WikiHomePage> createState() => _WikiHomePageState();
}

class _SectionEntry {
  const _SectionEntry(this.meta, this.nav, this.count);

  final WikiSectionMeta meta;
  final WikiNavNode? nav;
  final int count;
}

class _WikiHomePageState extends State<WikiHomePage> with RouteAware {
  final WikiService _service = WikiService.instance;
  final TextEditingController _queryCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  List<WikiDoc>? _docs;
  WikiManifest? _manifest;
  bool _fromCache = false;
  String? _error;
  List<WikiRecent> _recents = const [];
  String _query = '';
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    WikiDeepLink.setPath(null);
    _load();
    _reloadRecents();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) wikiRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    wikiRouteObserver.unsubscribe(this);
    _searchDebounce?.cancel();
    _queryCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 从文章返回时刷新最近浏览；深链直接落文章的场景也靠这里补上。
  @override
  void didPopNext() => _reloadRecents();

  Future<void> _load({bool force = false}) async {
    setState(() {
      _error = null;
      if (force) _docs = null;
    });
    try {
      final docs = await _service.loadIndex(force: force);
      if (!mounted) return;
      setState(() {
        _docs = docs;
        _fromCache = false;
      });
      // manifest 是增强项：后台加载，不阻塞目录出现
      unawaited(_loadManifest(force: force));
    } on WikiException catch (e) {
      if (!mounted) return;
      // loadIndex() 在没有落盘缓存时会再次抛 WikiException；这里必须兜住，
      // 否则异常从 initState 的 fire-and-forget 里冒出去，页面会永远停在 loading。
      List<WikiDoc> cached = const [];
      try {
        cached = await _service.loadIndex();
      } catch (_) {}
      if (!mounted) return;
      if (cached.isNotEmpty) {
        setState(() {
          _docs = cached;
          _manifest = _service.manifestSnapshot;
          _fromCache = true;
        });
        unawaited(_loadManifest(force: force));
      } else {
        setState(() => _error = e.message);
      }
    }
  }

  Future<void> _loadManifest({bool force = false}) async {
    try {
      final manifest = await _service.loadManifest(force: force);
      if (mounted) setState(() => _manifest = manifest);
    } catch (_) {
      // 拿不到 manifest 就继续用栏目兜底
    }
  }

  Future<void> _reloadRecents() async {
    final list = await _service.recents();
    if (mounted) setState(() => _recents = list);
  }

  void _onQueryChanged(String _) {
    _searchDebounce?.cancel();
    if (_queryCtrl.text.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _query = _queryCtrl.text.trim());
    });
  }

  Future<void> _openReader(String path, String title, {String? heading}) async {
    await openWikiPage(context, path, title, heading: heading);
    if (mounted) _reloadRecents();
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'WIKI',
      title: '知识库',
      actions: [
        FyIconButton(
          icon: Icons.refresh,
          label: '刷新',
          onTap: () => _load(force: true),
        ),
      ],
      body: _buildBody(context),
      // 底部固定检索框：目录翻多深都能随手查
      footer: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: FySearchField(
          controller: _queryCtrl,
          onChanged: _onQueryChanged,
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_error != null) {
      return FyBody(
        children: [
          const SizedBox(height: 48),
          FyNotice(_error!, onTap: () => _load(force: true)),
        ],
      );
    }
    final docs = _docs;
    if (docs == null) {
      return const Center(child: SizedBox(width: 140, child: FyProgress()));
    }

    if (_query.isNotEmpty) return _buildResults(docs, _query);
    return _buildDirectory(docs);
  }

  // ===== 检索结果 =====

  Widget _buildResults(List<WikiDoc> docs, String query) {
    final result = searchWikiGroups(docs, query);
    return FyBody(
      children: [
        WikiSearchResults(
          result: result,
          query: query,
          onOpen: (page, heading) =>
              _openReader(page.pagePath, page.title, heading: heading),
        ),
      ],
    );
  }

  // ===== 目录（无检索词）=====

  List<_SectionEntry> _sectionEntries(List<WikiDoc> docs) {
    final manifest = _manifest;
    final out = <_SectionEntry>[];
    final usedNav = <WikiNavNode>{};

    for (final meta in wikiSections) {
      final count = docs
          .where(
            (d) =>
                d.isListable &&
                !d.hasAnchor &&
                meta.containsLocation(d.location),
          )
          .length;
      WikiNavNode? nav =
          manifest?.section(meta.zh) ?? _matchNav(manifest, meta);
      if (nav != null) usedNav.add(nav);
      if (count > 0) out.add(_SectionEntry(meta, nav, count));
    }

    if (manifest != null) {
      for (final nav in manifest.nav) {
        if (usedNav.contains(nav)) continue;
        final pages = nav
            .flattenPages()
            .where((p) => p.path != null && p.path!.isNotEmpty)
            .toList();
        if (pages.isEmpty) continue;
        final prefix = pages.first.path!.split('/').first;
        final meta = WikiSectionMeta(
          prefixes: [prefix],
          zh: nav.title,
          en: 'WIKI',
          icon: Icons.article_outlined,
        );
        final count = docs
            .where(
              (d) =>
                  d.isListable &&
                  !d.hasAnchor &&
                  meta.containsLocation(d.location),
            )
            .length;
        if (count > 0) out.add(_SectionEntry(meta, nav, count));
      }
    }

    // 新顶层目录（manifest 尚未覆盖）也给出入口，避免只能在搜索里看到
    final covered = <String>{};
    for (final entry in out) {
      covered.addAll(entry.meta.prefixes);
    }
    final orphans = docs
        .where(
          (d) =>
              d.isListable &&
              !d.hasAnchor &&
              (d.section == null) &&
              !covered.contains(d.location.split('/').first),
        )
        .toList();
    if (orphans.isNotEmpty) {
      final prefix = orphans.first.location.split('/').first;
      out.add(
        _SectionEntry(
          WikiSectionMeta(
            prefixes: [prefix],
            zh: '其他内容',
            en: 'MORE',
            icon: Icons.more_horiz,
          ),
          null,
          orphans.length,
        ),
      );
    }
    return out;
  }

  WikiNavNode? _matchNav(WikiManifest? manifest, WikiSectionMeta meta) {
    if (manifest == null) return null;
    for (final nav in manifest.nav) {
      final hit = nav.flattenPages().any(
        (p) => p.path != null && meta.containsLocation(p.path!),
      );
      if (hit) return nav;
    }
    return null;
  }

  Widget _buildDirectory(List<WikiDoc> docs) {
    final c = FyColors.of(context);
    final sections = _sectionEntries(docs);
    final tagCount = collectWikiTags(docs).length;

    return FyBody(
      controller: _scroll,
      children: [
        // 故障速查直达：现场最常用的入口
        FyPanel(
          accentEdge: true,
          padding: const EdgeInsets.all(16),
          child: FyPressRow(
            padding: EdgeInsets.zero,
            onTap: () => _openReader(wikiQuickRefPath, '故障速查'),
            child: Row(
              children: [
                Icon(Icons.build_circle_outlined, size: 22, color: c.accentInk),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '故障速查',
                        style: FyType.disp(16, weight: 700, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '遇到问题先看这里：症状 → 排查步骤 → 处理办法',
                        style: FyType.text(12.5, color: c.dim, height: 1.4),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 13, color: c.dim),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        // 阅读路径：第一次来 / 想系统补基础
        FyPanel(
          padding: const EdgeInsets.all(16),
          child: FyPressRow(
            padding: EdgeInsets.zero,
            onTap: () => pushFyPage(context, const WikiReadingPathPage()),
            child: Row(
              children: [
                Icon(Icons.route_outlined, size: 22, color: c.ink2),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '阅读路径',
                        style: FyType.disp(16, weight: 700, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '按学习顺序把全站文章串成一条线',
                        style: FyType.text(12.5, color: c.dim, height: 1.4),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 13, color: c.dim),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        FySection(
          en: 'SECTIONS',
          cn: '栏目',
          children: [
            for (final entry in sections)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FyPanel(
                  padding: const EdgeInsets.all(14),
                  child: FyPressRow(
                    padding: EdgeInsets.zero,
                    onTap: () => pushFyPage(
                      context,
                      WikiSectionPage(
                        meta: entry.meta,
                        docs: docs,
                        nav: entry.nav,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(entry.meta.icon, size: 22, color: c.ink2),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.meta.zh,
                                style: FyType.disp(
                                  16,
                                  weight: 700,
                                  color: c.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FyMono(
                                '${entry.count} PAGES',
                                size: 10,
                                spacing: 2,
                                color: c.dim,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios, size: 13, color: c.dim),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FyPanel(
          padding: const EdgeInsets.all(14),
          child: FyPressRow(
            padding: EdgeInsets.zero,
            onTap: () => pushFyPage(context, const WikiTagsPage()),
            child: Row(
              children: [
                Icon(Icons.sell_outlined, size: 22, color: c.ink2),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '标签索引',
                        style: FyType.disp(16, weight: 700, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      FyMono(
                        '$tagCount TAGS · 跨栏目按主题查找',
                        size: 10,
                        spacing: 1,
                        color: c.dim,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 13, color: c.dim),
              ],
            ),
          ),
        ),
        if (_recents.isNotEmpty) ...[
          const SizedBox(height: 8),
          FySection(
            en: 'RECENT',
            cn: '最近浏览',
            children: [
              FyPanel(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final r in _recents.take(6))
                      FyPressRow(
                        onTap: () => _openReader(r.path, r.title),
                        child: Text(
                          r.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FyType.text(14, color: c.ink),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (_fromCache) ...[
          const SizedBox(height: 20),
          Center(child: FyTag('离线缓存 · 连网后自动更新', tone: FyTone.warn)),
        ],
        const SizedBox(height: 20),
        const Center(
          child: FyMono(
            'POWERED BY FEIYANG WIKI · MKDOCS',
            size: 10,
            spacing: 2,
          ),
        ),
        if (_manifest?.generated.isNotEmpty ?? false) ...[
          const SizedBox(height: 4),
          Center(
            child: FyMono(
              'WIKI BUILD ${_shortDate(_manifest!.generated)}',
              size: 9,
              spacing: 1,
            ),
          ),
        ],
      ],
    );
  }

  String _shortDate(String iso) =>
      iso.length >= 10 ? iso.substring(0, 10) : iso;
}
