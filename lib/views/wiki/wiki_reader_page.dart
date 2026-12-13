import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../core/constants/api_constants.dart';
import '../../fy/fy.dart';
import '../../mascot/mascot.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_deep_link.dart';
import '../../services/wiki_service.dart';
import '../common/image_preview.dart';
import '../tickets/announcement_page.dart' show fyMarkdownStyle;
import 'wiki_reading_path_page.dart';
import 'wiki_search_page.dart';
import 'wiki_tags_page.dart';

/// 站外链接交系统浏览器。
Future<void> launchWikiExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Wiki 阅读器：吃仓库 docs/ 的 Markdown 源（focapi getSource 代理直出，
/// 剥 front matter、提示块转引用、清 attr_list 后交给 flutter_markdown_plus）。
/// GFM 表格 / 强调 / 代码原生支持；样式沿用公告页同源的 fy Markdown 样式。
/// 链接：站内页面继续推入阅读器；标签链接进 fy 原生标签页；站外交系统浏览器。
/// 图片：相对地址按 Markdown 源目录解析，支持点击全屏预览与磁盘缓存。
class WikiReaderPage extends StatefulWidget {
  const WikiReaderPage({
    super.key,
    required this.path,
    required this.title,
    this.heading,
  });

  /// 页面路径（MkDocs 目录式，如 `handbook/`）
  final String path;

  /// 页面标题；深链启动时为空，由 manifest/front matter 补全。
  final String title;

  /// 打开后要滚动到的目标小节标题。
  final String? heading;

  @override
  State<WikiReaderPage> createState() => _WikiReaderPageState();
}

class _WikiLoad {
  const _WikiLoad({
    required this.source,
    required this.markdown,
    required this.meta,
    required this.headings,
  });

  final WikiSource source;
  final String markdown;
  final WikiPageMeta meta;
  final List<WikiHeading> headings;
}

class _WikiReaderPageState extends State<WikiReaderPage> with RouteAware {
  final WikiService _service = WikiService.instance;

  late Future<_WikiLoad> _future;
  List<WikiHeading> _headings = const [];
  String _title = '';
  bool _scrolledToTarget = false;

  /// 当前视口内的二级/三级标题，供宽屏目录与底部目录高亮。
  final ValueNotifier<String?> _activeHeading = ValueNotifier<String?>(null);

  /// 正文滚动控制器：刷新时保住阅读位置。
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _title = widget.title;
    _future = _load();
    WikiDeepLink.setPath(widget.path);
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
    _activeHeading.dispose();
    _scroll.dispose();
    // 返回到上一篇时，上一篇的 didPopNext 会重新写入自己的路径；
    // 返回到非 Wiki 页面则保持清空。
    WikiDeepLink.setPath(null);
    super.dispose();
  }

  @override
  void didPopNext() {
    WikiDeepLink.setPath(widget.path);
  }

  Future<_WikiLoad> _load() async {
    final source = await _service.loadSource(widget.path);
    try {
      await _service.loadManifest();
    } catch (_) {
      // manifest 是增强项；拿不到就用 front matter + 索引兜底
    }
    final fromMarkdown = WikiPageMeta.fromMarkdown(
      widget.path,
      source.markdown,
    );
    // manifest 优先，但它可能来自索引合成的兜底版（更新日期/描述为空）：
    // 空字段用 front matter 补齐。
    final manifestMeta = _service.pageMeta(widget.path);
    final meta = manifestMeta == null
        ? fromMarkdown
        : WikiPageMeta(
            path: widget.path,
            title: manifestMeta.title.isNotEmpty
                ? manifestMeta.title
                : fromMarkdown.title,
            description: manifestMeta.description.isNotEmpty
                ? manifestMeta.description
                : fromMarkdown.description,
            tags: manifestMeta.tags.isNotEmpty
                ? manifestMeta.tags
                : fromMarkdown.tags,
            owners: manifestMeta.owners.isNotEmpty
                ? manifestMeta.owners
                : fromMarkdown.owners,
            updated: manifestMeta.updated.isNotEmpty
                ? manifestMeta.updated
                : fromMarkdown.updated,
            sourceDir: manifestMeta.sourceDir,
            sourceFile: manifestMeta.sourceFile,
          );
    final markdown = prepareWikiMarkdown(source.markdown);
    final headings = parseWikiHeadings(markdown);
    final title = widget.title.trim().isNotEmpty
        ? widget.title.trim()
        : (meta.title.isNotEmpty ? meta.title : widget.path);
    final load = _WikiLoad(
      source: source,
      markdown: markdown,
      meta: meta,
      headings: headings,
    );
    if (mounted) {
      setState(() {
        _headings = headings;
        _title = title;
      });
    }
    _service.touchRecent(widget.path, title);
    return load;
  }

  Future<void> _refresh() async {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final future = _load();
    setState(() {
      _future = future;
      _scrolledToTarget = false;
    });
    try {
      await future;
    } catch (_) {
      // 错误由 FutureBuilder 呈现
    }
    if (!mounted) return;
    // 刷新期间 FutureBuilder 会先切到 loading，ListView 被摘下；等正文重建后
    // 再把阅读位置恢复，避免长文刷新后跳回顶部。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(offset.clamp(0.0, max));
    });
  }

  void _reload() => _refresh();

  /// 相对地址的候选绝对地址：manifest 有 sourceDir 时只有一个；
  /// 否则按「父目录 / 页面目录」两个候选。
  List<Uri> _refCandidates(Uri uri) {
    if (uri.hasScheme) return [uri];
    final wiki = Uri.parse(ApiConstants.wikiOrigin);
    final out = <Uri>[];
    for (final dir in _service.sourceDirCandidates(widget.path)) {
      final target = wiki.resolve('/$dir').resolveUri(uri);
      if (!out.contains(target)) out.add(target);
    }
    return out;
  }

  /// 去掉 MkDocs 输出/源文件后缀，得到页面路径。
  String _wikiPath(String path) {
    var p = path;
    if (p.endsWith('index.html')) {
      p = p.substring(0, p.length - 'index.html'.length);
    }
    if (p.endsWith('.md')) {
      p = p.substring(0, p.length - '.md'.length);
    }
    return p;
  }

  void _openPath(String path, String title, {String? heading}) {
    if (path == 'reading-path/') {
      pushFyPage(context, const WikiReadingPathPage());
      return;
    }
    pushFyPage(
      context,
      WikiReaderPage(path: path, title: title, heading: heading),
    );
  }

  /// 链接分流：站内页面推入阅读器；标签链接进 fy 原生标签页；
  /// tags/ 索引页与站外链接交系统浏览器。
  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null ||
        href.startsWith('#') ||
        href.startsWith('mailto:') ||
        href.startsWith('javascript:')) {
      return; // 页内锚点 / 非网页链接不做动作
    }
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    final wikiHost = Uri.parse(ApiConstants.wikiOrigin).host;
    if (uri.host.isNotEmpty && uri.host != wikiHost) {
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        launchWikiExternal(uri.toString());
      }
      return;
    }
    final candidates = _refCandidates(uri);

    // 标签链接（tags/#tag:x）→ fy 原生标签页；标签索引页 → 标签墙。
    for (final target in candidates) {
      if (target.host != wikiHost) continue;
      if (_wikiPath(target.path).startsWith('tags')) {
        final frag = target.fragment;
        final tag = frag.startsWith('tag:') ? frag.substring(4) : null;
        if (!mounted) return;
        pushFyPage(context, WikiTagsPage(tag: tag));
        return;
      }
    }

    // 站内页面：按索引存在性择候选。
    Uri? picked;
    for (final target in candidates) {
      if (target.host != wikiHost) continue;
      if (await _service.hasPage(_wikiPath(target.path))) {
        picked = target;
        break;
      }
    }
    picked ??= candidates.first;
    final p = _wikiPath(picked.path);
    final normalized = WikiService.sanitizeWikiPath(p);
    if (normalized == null || normalized == widget.path || !mounted) return;
    final targetTitle = _service.pageMeta(normalized)?.title ?? p;
    _openPath(normalized, targetTitle);
  }

  /// 图片：相对地址以源目录为基准，交给 [_WikiImage] 按候选顺序尝试。
  Widget _imageBuilder(Uri uri, String? title, String? alt) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: _WikiImage(
        candidates: _refCandidates(uri),
        alt: alt,
        title: title,
      ),
    );
  }

  MarkdownStyleSheet _style(BuildContext context) {
    final c = FyColors.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 640;
    return fyMarkdownStyle(context).copyWith(
      // 正文链接跟设计系统走，避免默认亮蓝色在红/黑/黄界面里跳出来。
      a: TextStyle(
        color: c.accentInk,
        decoration: TextDecoration.underline,
        decorationColor: c.accentInk,
      ),
      strong: FyType.text(14, weight: 700, color: c.ink),
      em: FyType.text(14, color: c.ink2),
      h4: FyType.disp(14, weight: 700, color: c.ink),
      h5: FyType.disp(13, weight: 700, color: c.ink2),
      h6: FyType.disp(13, weight: 700, color: c.dim),
      code: FyType.mono(12.5, color: c.accentInk),
      codeblockDecoration: BoxDecoration(
        color: c.panel2,
        border: Border.all(color: c.rule, width: Fy.hairline),
      ),
      tableHead: FyType.text(narrow ? 12 : 13, weight: 600, color: c.ink),
      tableBody: FyType.text(narrow ? 12 : 13, color: c.ink, height: 1.5),
      tableBorder: TableBorder.all(color: c.rule, width: Fy.hairline),
      tableHeadAlign: TextAlign.left,
      tablePadding: const EdgeInsets.all(8),
      // 宽屏保留固有列宽（长链接不挤压正文）；窄屏改用弹性列宽，
      // 让「症状 / 阅读」两列都留在屏内，避免右列整列看不到。
      tableColumnWidth: narrow
          ? const FlexColumnWidth()
          : const IntrinsicColumnWidth(),
      tableScrollbarThumbVisibility: !narrow,
      blockquoteDecoration: BoxDecoration(
        color: c.panel2,
        border: Border(left: BorderSide(color: c.accent, width: 3)),
      ),
    );
  }

  Map<String, MarkdownElementBuilder> _headingBuilders(
    MarkdownStyleSheet style,
    List<WikiHeading> headings,
  ) {
    final map = <String, MarkdownElementBuilder>{};
    for (var level = 1; level <= 6; level++) {
      final levelHeadings = headings
          .where((h) => h.level == level)
          .toList(growable: false);
      if (levelHeadings.isEmpty) continue;
      final padding = switch (level) {
        1 => style.h1Padding ?? EdgeInsets.zero,
        2 => style.h2Padding ?? EdgeInsets.zero,
        3 => style.h3Padding ?? EdgeInsets.zero,
        4 => style.h4Padding ?? EdgeInsets.zero,
        5 => style.h5Padding ?? EdgeInsets.zero,
        _ => style.h6Padding ?? EdgeInsets.zero,
      };
      map['h$level'] = _WikiHeadingBuilder(
        headings: levelHeadings,
        padding: padding,
        activeHeading: _activeHeading,
      );
    }
    return map;
  }

  Future<void> _scrollToHeading(String title) async {
    final norm = normalizeWikiHeadingTitle(title);
    WikiHeading? hit;
    for (final h in _headings) {
      if (h.normalized == norm) {
        hit = h;
        break;
      }
    }
    if (hit == null) {
      for (final h in _headings) {
        if (h.normalized.contains(norm) || norm.contains(h.normalized)) {
          hit = h;
          break;
        }
      }
    }
    final ctx = hit?.key.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.04,
    );
  }

  void _showToc() {
    final toc = _headings
        .where((h) => h.level >= 2 && h.level <= 4)
        .toList(growable: false);
    if (toc.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => _WikiTocSheet(
        headings: toc,
        activeHeading: _activeHeading,
        onTap: (heading) {
          Navigator.of(sheetContext).pop();
          Future<void>.delayed(
            const Duration(milliseconds: 160),
            () => _scrollToHeading(heading.title),
          );
        },
      ),
    );
  }

  Future<void> _copyLink() async {
    final url = '${ApiConstants.wikiOrigin}/${widget.path}';
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已复制文章链接'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      // Web 剪贴板可能因权限/焦点被拒；不要静默失败。
      if (!mounted) return;
      showFyToast(context, '复制失败，请手动选择链接', tone: FyTone.danger);
    }
  }

  Future<void> _openOriginal() =>
      launchWikiExternal('${ApiConstants.wikiOrigin}/${widget.path}');

  Widget _metaLine(WikiPageMeta meta) {
    final parts = <String>[];
    if (meta.updated.isNotEmpty) parts.add('更新于 ${meta.updated}');
    if (meta.owners.isNotEmpty) parts.add(meta.owners.join(' · '));
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FyMono(
        parts.join('  ·  '),
        size: 10.5,
        spacing: 1,
        color: FyColors.of(context).dim,
      ),
    );
  }

  Widget _tags(WikiPageMeta meta) {
    if (meta.tags.isEmpty) return const SizedBox.shrink();
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FyMono('TAGS', size: 10, spacing: 2, color: c.dim),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in meta.tags)
                FyChip(
                  tag,
                  selected: false,
                  onTap: (_) => pushFyPage(context, WikiTagsPage(tag: tag)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionRow(IconData icon, String label) {
    final c = FyColors.of(context);
    return Row(
      children: [
        Icon(icon, size: 17, color: c.ink2),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: FyType.text(13.5, color: c.ink2)),
        ),
        Icon(Icons.chevron_right, size: 16, color: c.dim),
      ],
    );
  }

  Widget _actions(WikiPageMeta meta) {
    final sourceFile = _sourceFile(meta);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: FyPanel(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FyPressRow(
              onTap: _copyLink,
              child: _actionRow(Icons.link, '复制文章链接'),
            ),
            FyPressRow(
              onTap: _openOriginal,
              child: _actionRow(Icons.open_in_new, '在 Wiki 站打开'),
            ),
            if (sourceFile != null)
              FyPressRow(
                onTap: () => launchWikiExternal(
                  'https://github.com/fyscu/wiki/edit/main/docs/$sourceFile',
                ),
                child: _actionRow(Icons.edit_outlined, '在 GitHub 编辑此页'),
              ),
            FyPressRow(
              onTap: _reload,
              child: _actionRow(Icons.refresh, '刷新正文'),
            ),
          ],
        ),
      ),
    );
  }

  /// 源文件路径：manifest 直接给出；否则用 sourceDir 推导
  /// （目录首页 docs/x/index.md 与普通页 docs/x/y.md 两种情况）。
  String? _sourceFile(WikiPageMeta meta) {
    if ((meta.sourceFile ?? '').isNotEmpty) return meta.sourceFile;
    final dir = meta.sourceDir;
    if (dir == null) return null;
    final p = widget.path;
    if (p == dir) return '${p}index.md';
    final base = p.endsWith('/') ? p.substring(0, p.length - 1) : p;
    return '$base.md';
  }

  Widget _neighbors() {
    final neighbors = _service.neighbors(widget.path);
    if (neighbors.isEmpty) return const SizedBox.shrink();
    final c = FyColors.of(context);
    Widget row(WikiPageMeta meta, bool next) {
      return FyPressRow(
        onTap: () => _openPath(meta.path, meta.title),
        child: Row(
          children: [
            if (!next) ...[
              Icon(Icons.arrow_back, size: 16, color: c.dim),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: next
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  FyMono(
                    next ? '下一篇' : '上一篇',
                    size: 9.5,
                    spacing: 1,
                    color: c.dim,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: next ? TextAlign.right : TextAlign.left,
                    style: FyType.text(13.5, color: c.ink),
                  ),
                ],
              ),
            ),
            if (next) ...[
              const SizedBox(width: 10),
              Icon(Icons.arrow_forward, size: 16, color: c.dim),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: FyPanel(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (neighbors.previous != null) row(neighbors.previous!, false),
            if (neighbors.next != null) row(neighbors.next!, true),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final section = _sectionMeta;
    final tocAvailable = _headings.any((h) => h.level >= 2 && h.level <= 4);
    final narrowTitle = MediaQuery.sizeOf(context).width < 420;
    return FyPage(
      en: section?.en ?? 'WIKI',
      title: _title.isEmpty ? widget.title : _title,
      titleSize: narrowTitle ? 17 : 20,
      actions: [
        FyIconButton(
          icon: Icons.search,
          label: '检索',
          onTap: () => pushFyPage(context, const WikiSearchPage()),
        ),
        if (tocAvailable)
          FyIconButton(icon: Icons.toc, label: '目录', onTap: _showToc),
      ],
      body: Stack(
        children: [
          Positioned.fill(
            child: FutureBuilder<_WikiLoad>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: SizedBox(width: 140, child: FyProgress()),
                  );
                }
                final err = snap.error;
                final load = snap.data;
                if (err != null || load == null) {
                  final message = err is WikiException ? err.message : '页面加载失败';
                  return FyBody(
                    children: [
                      const SizedBox(height: 48),
                      FyNotice(message, onTap: _reload),
                    ],
                  );
                }
                if (!_scrolledToTarget) {
                  _scrolledToTarget = true;
                  final target = widget.heading;
                  if (target != null && target.isNotEmpty) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => Future<void>.delayed(
                        const Duration(milliseconds: 220),
                        () => _scrollToHeading(target),
                      ),
                    );
                  }
                }
                final style = _style(context);
                final article = FyBody(
                  maxWidth: 720,
                  onRefresh: _refresh,
                  controller: _scroll,
                  children: [
                    if (load.source.offline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FyTag('离线缓存 · 内容可能滞后', tone: FyTone.warn),
                        ),
                      ),
                    _metaLine(load.meta),
                    MarkdownBody(
                      data: load.markdown,
                      selectable: true,
                      styleSheet: style,
                      builders: _headingBuilders(style, load.headings),
                      onTapLink: _onTapLink,
                      imageBuilder: _imageBuilder,
                    ),
                    _tags(load.meta),
                    _actions(load.meta),
                    _neighbors(),
                    const SizedBox(height: 8),
                  ],
                );
                final toc = load.headings
                    .where((h) => h.level >= 2 && h.level <= 3)
                    .toList(growable: false);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 1100 || toc.isEmpty) {
                      return article;
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: article),
                        SizedBox(
                          width: 240,
                          child: _WikiTocRail(
                            headings: toc,
                            activeHeading: _activeHeading,
                            onTap: (h) => _scrollToHeading(h.title),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          // Wiki 阅读时的飞扬娘：窄屏悬浮右下，宽屏在右边缘常驻（不压正文）
          Positioned(
            right: 16,
            bottom: 88,
            child: LayoutBuilder(
              builder: (context, box) => MascotInteractive(
                MascotPose.smile,
                slot: MascotSlot.wiki,
                height: box.maxWidth >= 1100 ? 160 : 96,
                semanticLabel: 'Wiki 阅读页的飞扬娘，点击互动',
              ),
            ),
          ),
        ],
      ),
    );
  }

  WikiSectionMeta? get _sectionMeta {
    for (final meta in wikiSections) {
      if (meta.containsLocation(widget.path)) return meta;
    }
    return null;
  }
}

/// 目录底部面板：按标题层级缩进，点击滚动。
class _WikiTocSheet extends StatelessWidget {
  const _WikiTocSheet({
    required this.headings,
    required this.onTap,
    required this.activeHeading,
  });

  final List<WikiHeading> headings;
  final ValueChanged<WikiHeading> onTap;
  final ValueListenable<String?> activeHeading;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Container(
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(top: BorderSide(color: c.rule)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: Row(
                    children: [
                      FyMono(
                        'CONTENTS · 目录',
                        size: 10.5,
                        spacing: 2,
                        color: c.dim,
                      ),
                      const Spacer(),
                      FyIconButton(
                        icon: Icons.close,
                        label: '关闭',
                        size: 18,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ValueListenableBuilder<String?>(
                    valueListenable: activeHeading,
                    builder: (context, active, _) => ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 20),
                      children: [
                        for (final heading in headings)
                          FyPressRow(
                            padding: EdgeInsets.fromLTRB(
                              8 + (heading.level - 2) * 14,
                              10,
                              8,
                              10,
                            ),
                            onTap: () => onTap(heading),
                            accentBar: active == heading.normalized,
                            child: Text(
                              heading.title,
                              style: FyType.text(
                                13.5,
                                weight: active == heading.normalized
                                    ? 700
                                    : (heading.level == 2 ? 600 : 400),
                                color: active == heading.normalized
                                    ? c.accentInk
                                    : (heading.level == 2 ? c.ink : c.ink2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 自定义标题渲染：给每个标题挂 GlobalKey，供 TOC / 检索命中滚动。
/// 标题里通常是纯文本；若索引对不上（setext 等），返回 null 走默认渲染。
class _WikiHeadingBuilder extends MarkdownElementBuilder {
  _WikiHeadingBuilder({
    required this.headings,
    required this.padding,
    required this.activeHeading,
  });

  final List<WikiHeading> headings;
  final EdgeInsets padding;
  final ValueNotifier<String?> activeHeading;

  int _next = 0;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    if (_next >= headings.length) {
      _next += 1;
      return null;
    }
    final heading = headings[_next++];
    final text = Text(
      element.textContent.replaceAll('\u200b', ''),
      style: preferredStyle,
    );
    // 只跟踪二级/三级标题（目录里展示的层级），用于右侧目录高亮。
    final content = heading.level >= 2 && heading.level <= 3
        ? VisibilityDetector(
            key: ValueKey<String>('wiki-heading-${heading.normalized}'),
            onVisibilityChanged: (info) {
              if (info.visibleFraction >= 0.45) {
                activeHeading.value = heading.normalized;
              }
            },
            child: text,
          )
        : text;
    return Padding(
      padding: padding,
      child: KeyedSubtree(key: heading.key, child: content),
    );
  }
}

/// Wiki 图片：按候选顺序加载，首个成功即用；点击全屏预览，alt 作语义/图注。
///
/// 相对图片地址的基准有「父目录 / 页面目录」两种可能：普通页面用父目录，
/// 目录首页（docs/x/index.md）用页面目录。父目录命中时不会发第二次请求；
/// 只有 404/网络失败才切到下一个候选，全部失败才显示「图片加载失败」。
class _WikiImage extends StatefulWidget {
  const _WikiImage({required this.candidates, this.alt, this.title});

  final List<Uri> candidates;
  final String? alt;
  final String? title;

  @override
  State<_WikiImage> createState() => _WikiImageState();
}

class _WikiImageState extends State<_WikiImage> {
  int _index = 0;
  bool _advanceScheduled = false;
  bool _visible = false;
  final Key _detectorKey = UniqueKey();

  String get _url => widget.candidates[_index].toString();

  void _tryNext() {
    if (_advanceScheduled || _index + 1 >= widget.candidates.length) return;
    _advanceScheduled = true;
    // errorWidget 在 build 期间调用，不能直接 setState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _advanceScheduled = false;
      setState(() => _index += 1);
    });
  }

  // 未进入视口的占位不做动画：长文里可能同时挂几十个占位，动画 ticker 会白跑
  Widget _placeholder() => AspectRatio(
    aspectRatio: 2.6,
    child: FyHatch(alpha: 0.1, child: const SizedBox.expand()),
  );

  Widget _progress(BuildContext context, DownloadProgress progress) {
    final value = progress.progress;
    if (value == null) {
      // 进入视口后、拿到 contentLength 之前的等待态：给一句明确文案，
      // 避免大块斜线被误认为「图片裂了」。
      final c = FyColors.of(context);
      return AspectRatio(
        aspectRatio: 2.6,
        child: FyHatch(
          alpha: 0.1,
          child: Center(child: FyMono('图片加载中…', size: 10, color: c.dim)),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 2.6,
      child: FyHatch(
        alpha: 0.12,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 150,
            child: FyProgress(value: value.clamp(0.0, 1.0)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final caption = (widget.alt ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_visible)
          // 图片进入视口前只占位，避免长文一次拉完所有截图
          VisibilityDetector(
            key: _detectorKey,
            onVisibilityChanged: (info) {
              if (_visible || !mounted) return;
              if (info.visibleFraction > 0.01) {
                setState(() => _visible = true);
              }
            },
            child: _placeholder(),
          )
        else
          ClipPath(
            clipper: const ShapeBorderClipper(shape: FyCutBorder()),
            child: Semantics(
              image: true,
              label: caption.isNotEmpty ? caption : widget.title,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showImagePreview(context, _url),
                child: CachedNetworkImage(
                  imageUrl: _url,
                  fit: BoxFit.contain,
                  alignment: Alignment.centerLeft,
                  fadeInDuration: const Duration(milliseconds: 180),
                  progressIndicatorBuilder: (context, url, progress) =>
                      _progress(context, progress),
                  errorWidget: (context, url, error) {
                    if (_index + 1 < widget.candidates.length) {
                      _tryNext();
                      return _placeholder();
                    }
                    return FyMono('图片加载失败', size: 11, color: c.dim);
                  },
                ),
              ),
            ),
          ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(
              caption,
              style: FyType.text(11.5, color: c.dim, height: 1.4),
            ),
          ),
      ],
    );
  }
}

/// 宽屏右侧常驻目录。窄屏用底部面板（[_WikiTocSheet]）。
class _WikiTocRail extends StatelessWidget {
  const _WikiTocRail({
    required this.headings,
    required this.onTap,
    required this.activeHeading,
  });

  final List<WikiHeading> headings;
  final ValueChanged<WikiHeading> onTap;
  final ValueListenable<String?> activeHeading;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FyMono('CONTENTS · 目录', size: 10, spacing: 2, color: c.dim),
          const SizedBox(height: 10),
          Expanded(
            child: ValueListenableBuilder<String?>(
              valueListenable: activeHeading,
              builder: (context, active, _) => ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final heading in headings)
                    FyPressRow(
                      padding: EdgeInsets.fromLTRB(
                        2 + (heading.level - 2) * 10,
                        8,
                        2,
                        8,
                      ),
                      onTap: () => onTap(heading),
                      accentBar: active == heading.normalized,
                      child: Text(
                        heading.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: FyType.text(
                          12.5,
                          weight: active == heading.normalized
                              ? 700
                              : (heading.level == 2 ? 600 : 400),
                          color: active == heading.normalized
                              ? c.accentInk
                              : (heading.level == 2 ? c.ink2 : c.dim),
                          height: 1.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
