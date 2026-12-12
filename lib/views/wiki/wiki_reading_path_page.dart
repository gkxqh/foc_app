import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_deep_link.dart';
import '../../services/wiki_service.dart';
import 'wiki_reader_page.dart';

/// 阅读路径原生页：把 reading-path.md 里的「阶段 + 编号文章列表」解析成
/// fy 卡片，避免 attr_list / HTML 包裹在 Markdown 渲染器里露出字面量。
class WikiReadingPathPage extends StatefulWidget {
  const WikiReadingPathPage({super.key});

  @override
  State<WikiReadingPathPage> createState() => _WikiReadingPathPageState();
}

class _ReadingStage {
  const _ReadingStage({
    required this.number,
    required this.title,
    this.description = '',
    this.items = const [],
  });

  final String number;
  final String title;
  final String description;
  final List<_ReadingItem> items;
}

class _ReadingItem {
  const _ReadingItem({
    required this.number,
    required this.title,
    required this.path,
    this.description = '',
  });

  final String number;
  final String title;
  final String path;
  final String description;
}

class _WikiReadingPathPageState extends State<WikiReadingPathPage>
    with RouteAware {
  final WikiService _service = WikiService.instance;

  Future<_ReadingPathData>? _future;
  Set<String> _visited = const {};

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadVisited();
  }

  Future<void> _loadVisited() async {
    final list = await _service.recents();
    if (mounted) {
      setState(() => _visited = {for (final r in list) r.path});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) wikiRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() => _loadVisited();

  @override
  void dispose() {
    wikiRouteObserver.unsubscribe(this);
    super.dispose();
  }

  Future<_ReadingPathData> _load() async {
    final source = await _service.loadSource('reading-path/');
    final body = stripWikiAttrList(splitWikiFrontMatter(source.markdown).body);
    final meta = WikiPageMeta.fromMarkdown('reading-path/', source.markdown);
    return _ReadingPathData(
      title: meta.title.isEmpty ? '阅读路径' : meta.title,
      description: meta.description,
      stages: _parseStages(body),
      offline: source.offline,
    );
  }

  List<_ReadingStage> _parseStages(String md) {
    final stages = <_ReadingStage>[];
    String? number;
    String? title;
    final description = StringBuffer();
    var items = <_ReadingItem>[];
    var inQuote = false;

    void flush() {
      if (title == null) return;
      stages.add(
        _ReadingStage(
          number: number ?? '',
          title: title!,
          description: description.toString().trim(),
          items: List.unmodifiable(items),
        ),
      );
      number = null;
      title = null;
      description.clear();
      items = <_ReadingItem>[];
      inQuote = false;
    }

    for (final line in md.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('## ')) {
        flush();
        final heading = trimmed.substring(3).trim();
        final m = RegExp(r'^(\d+)[\s　]+(.+)$').firstMatch(heading);
        number = m?.group(1);
        title = m?.group(2) ?? heading;
        continue;
      }
      if (title == null) continue;
      if (trimmed.startsWith('> ')) {
        if (inQuote && description.isNotEmpty) description.write(' ');
        description.write(trimmed.substring(2).trim());
        inQuote = true;
        continue;
      }
      inQuote = false;
      final m = RegExp(
        r'^(\d+)\.\s+\[([^\]]+)\]\(([^)]+)\)\s*(?:[—–-]\s*(.*))?$',
      ).firstMatch(trimmed);
      if (m == null) continue;
      var path = m.group(3)!.trim();
      path = path.split('?').first;
      path = path.replaceFirst(RegExp(r'\.md$'), '');
      if (path.startsWith('/')) path = path.substring(1);
      path = normalizeWikiPath(path);
      items.add(
        _ReadingItem(
          number: m.group(1)!,
          title: _stripZwsp(m.group(2)!),
          path: path,
          description: _stripZwsp(m.group(4) ?? '').trim(),
        ),
      );
    }
    flush();
    return stages;
  }

  String _stripZwsp(String s) => s.replaceAll('\u200b', '');

  void _open(String path, String title) {
    pushFyPage(context, WikiReaderPage(path: path, title: title));
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'READING PATH',
      title: '阅读路径',
      body: FutureBuilder<_ReadingPathData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox(width: 140, child: FyProgress()),
            );
          }
          final err = snap.error;
          final data = snap.data;
          if (err != null || data == null) {
            final message = err is WikiException ? err.message : '阅读路径加载失败';
            return FyBody(
              children: [
                const SizedBox(height: 48),
                FyNotice(
                  message,
                  onTap: () => setState(() => _future = _load()),
                ),
              ],
            );
          }
          return _buildBody(context, data);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, _ReadingPathData data) {
    final c = FyColors.of(context);
    final total = data.stages.fold<int>(0, (sum, s) => sum + s.items.length);
    return FyBody(
      children: [
        if (data.offline)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FyTag('离线缓存 · 内容可能滞后', tone: FyTone.warn),
            ),
          ),
        FyPanel(
          accentEdge: true,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FyMono('READING PATH', size: 10, spacing: 2, color: c.accentInk),
              const SizedBox(height: 6),
              Text(
                data.description.isEmpty
                    ? '把全站文章按学习顺序串成一条线，像课程一样从上往下读。'
                    : data.description,
                style: FyType.text(14, color: c.ink, height: 1.6),
              ),
              const SizedBox(height: 10),
              FyMono(
                '$total PAGES · ${data.stages.length} STAGES',
                size: 10,
                spacing: 2,
                color: c.dim,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        for (final stage in data.stages) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                FyMono(
                  stage.number.padLeft(2, '0'),
                  size: 12,
                  spacing: 2,
                  color: c.accentInk,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    stage.title,
                    style: FyType.disp(16, weight: 700, color: c.ink),
                  ),
                ),
              ],
            ),
          ),
          if (stage.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10, left: 2),
              child: Text(
                stage.description,
                style: FyType.text(12.5, color: c.dim, height: 1.6),
              ),
            ),
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < stage.items.length; i++)
                  _PathRow(
                    item: stage.items[i],
                    visited: _visited.contains(stage.items[i].path),
                    onTap: () =>
                        _open(stage.items[i].path, stage.items[i].title),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ReadingPathData {
  const _ReadingPathData({
    required this.title,
    required this.description,
    required this.stages,
    required this.offline,
  });

  final String title;
  final String description;
  final List<_ReadingStage> stages;
  final bool offline;
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.item,
    required this.visited,
    required this.onTap,
  });

  final _ReadingItem item;
  final bool visited;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPressRow(
      onTap: onTap,
      accentBar: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: FyMono(
              item.number.padLeft(2, '0'),
              size: 10,
              spacing: 1,
              color: visited ? c.accentInk : c.dim,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: FyType.text(
                    14,
                    weight: visited ? 600 : 400,
                    color: c.ink,
                  ),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.description,
                    style: FyType.text(11.5, color: c.dim, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
          if (visited)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Icon(Icons.check, size: 15, color: c.accentInk),
            ),
        ],
      ),
    );
  }
}
