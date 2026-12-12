import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_service.dart';
import 'wiki_navigation.dart';

/// Wiki 标签页：MkDocs 的标签网格依赖它自己的 CSS，直接渲染 HTML 是散的；
/// 标签数据本来就在索引里（每篇文档带 tags 数组），用 fy 原生呈现反而更干净。
/// [tag] 为空 → 标签墙；否则 → 该标签下的文档列表。
class WikiTagsPage extends StatefulWidget {
  const WikiTagsPage({super.key, this.tag});

  final String? tag;

  @override
  State<WikiTagsPage> createState() => _WikiTagsPageState();
}

class _WikiTagsPageState extends State<WikiTagsPage> {
  final WikiService _service = WikiService.instance;
  List<WikiDoc>? _docs;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final docs = await _service.loadIndex();
      if (!mounted) return;
      setState(() => _docs = docs);
    } on WikiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tag = widget.tag;
    if (tag == null || tag.isEmpty) return _buildWall();
    return _buildTagDocs(tag);
  }

  // ===== 标签墙 =====

  Widget _buildWall() {
    return FyPage(
      en: 'TAGS',
      title: '标签',
      body: _withState((docs) {
        final tags = collectWikiTags(docs);
        final c = FyColors.of(context);
        return FyBody(
          children: [
            FyMono('${tags.length} TAGS', size: 11, spacing: 2, color: c.dim),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in tags)
                  FyChip(
                    '${entry.key} · ${entry.value}',
                    selected: false,
                    onTap: (_) =>
                        pushFyPage(context, WikiTagsPage(tag: entry.key)),
                  ),
              ],
            ),
          ],
        );
      }),
    );
  }

  // ===== 标签下的文档 =====

  Widget _buildTagDocs(String tag) {
    return FyPage(
      en: 'TAG',
      title: tag,
      body: _withState((docs) {
        final list = docsOfTag(docs, tag);
        final c = FyColors.of(context);
        return FyBody(
          children: [
            FyMono('${list.length} PAGES', size: 11, spacing: 2, color: c.dim),
            const SizedBox(height: 10),
            if (list.isEmpty)
              FyEmpty('这个标签下还没有内容')
            else
              FyPanel(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final doc in list)
                      FyPressRow(
                        onTap: () =>
                            openWikiPage(context, doc.pagePath, doc.title),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: FyType.text(
                                14.5,
                                color: c.ink,
                                height: 1.4,
                              ),
                            ),
                            if (_summary(doc).isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                _summary(doc),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FyType.text(
                                  12,
                                  color: c.dim,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }

  String _summary(WikiDoc doc) {
    final description =
        WikiService.instance.pageMeta(doc.pagePath)?.description ?? '';
    return description.isNotEmpty ? description : wikiDocSummary(doc);
  }

  Widget _withState(Widget Function(List<WikiDoc> docs) builder) {
    if (_error != null) {
      return FyBody(
        children: [
          const SizedBox(height: 48),
          FyNotice(_error!, onTap: _load),
        ],
      );
    }
    final docs = _docs;
    if (docs == null) {
      return const Center(child: SizedBox(width: 140, child: FyProgress()));
    }
    return builder(docs);
  }
}
