import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_service.dart';
import 'wiki_navigation.dart';
import 'wiki_reader_page.dart' show launchWikiExternal;

/// Wiki 栏目页：按 MkDocs 导航的顺序和二级分组列出页面。
/// manifest 不可用时退回 [wikiFallbackGroups] 的本地分组。
class WikiSectionPage extends StatelessWidget {
  const WikiSectionPage({
    super.key,
    required this.meta,
    required this.docs,
    this.nav,
  });

  final WikiSectionMeta meta;
  final List<WikiDoc> docs;
  final WikiNavNode? nav;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final byPath = <String, WikiDoc>{};
    for (final d in docs) {
      if (d.isListable && !d.hasAnchor) byPath[d.pagePath] = d;
    }
    final pages = docs
        .where(
          (d) =>
              d.isListable && !d.hasAnchor && meta.containsLocation(d.location),
        )
        .toList();
    final blocks = _blocks(byPath);
    final externals = _externals();

    return FyPage(
      en: meta.en,
      title: meta.zh,
      body: FyBody(
        children: [
          FyMono('${pages.length} PAGES', size: 11, spacing: 2, color: c.dim),
          const SizedBox(height: 12),
          if (blocks.isEmpty)
            const FyEmpty('这个栏目还没有页面')
          else
            for (final block in blocks) ...[
              if (block.title != null) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 8),
                  child: FyMono(
                    block.title!.toUpperCase(),
                    size: 10,
                    spacing: 2,
                    color: c.dim,
                  ),
                ),
              ],
              FyPanel(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final doc in block.docs) _PageRow(doc: doc)],
                ),
              ),
              const SizedBox(height: 14),
            ],
          if (externals.isNotEmpty)
            FyPanel(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final node in externals)
                    FyPressRow(
                      onTap: () => launchWikiExternal(node.url!),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              node.title,
                              style: FyType.text(14.5, color: c.ink),
                            ),
                          ),
                          Icon(Icons.open_in_new, size: 15, color: c.dim),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<_SectionBlock> _blocks(Map<String, WikiDoc> byPath) {
    final node = nav;
    if (node != null) {
      final topPages = <WikiDoc>[];
      final groups = <_SectionBlock>[];
      final seen = <String>{};
      for (final child in node.children) {
        if (child.isExternal) continue;
        if (child.isPage) {
          final doc = byPath[child.path];
          if (doc != null && seen.add(doc.pagePath)) topPages.add(doc);
          continue;
        }
        final groupDocs = <WikiDoc>[];
        for (final page in child.flattenPages()) {
          final path = page.path;
          if (path == null || path.isEmpty) continue;
          final doc = byPath[path];
          if (doc != null && seen.add(doc.pagePath)) groupDocs.add(doc);
        }
        if (groupDocs.isNotEmpty) {
          groups.add(_SectionBlock(child.title, groupDocs));
        }
      }
      final out = <_SectionBlock>[];
      if (topPages.isNotEmpty) out.add(_SectionBlock(null, topPages));
      out.addAll(groups);
      // manifest 里漏掉的页面（例如新加但未进 nav）补在末尾
      final rest = byPath.values
          .where(
            (d) => meta.containsLocation(d.location) && seen.add(d.pagePath),
          )
          .toList();
      if (rest.isNotEmpty) out.add(_SectionBlock('其他页面', rest));
      return out;
    }

    final specs = wikiFallbackGroups[meta.en] ?? const <WikiGroupSpec>[];
    if (specs.isEmpty) {
      return [
        _SectionBlock(
          null,
          byPath.values
              .where((d) => meta.containsLocation(d.location))
              .toList(),
        ),
      ];
    }
    final grouped = <String>{};
    final out = <_SectionBlock>[];
    for (final spec in specs) {
      final groupDocs = <WikiDoc>[];
      for (final path in spec.paths) {
        final doc = byPath[path];
        if (doc != null && grouped.add(path)) groupDocs.add(doc);
      }
      if (groupDocs.isNotEmpty) out.add(_SectionBlock(spec.title, groupDocs));
    }
    final rest = byPath.values
        .where(
          (d) => meta.containsLocation(d.location) && grouped.add(d.pagePath),
        )
        .toList();
    if (rest.isNotEmpty) {
      out.insert(0, _SectionBlock(null, rest));
    }
    return out;
  }

  List<WikiNavNode> _externals() {
    final out = <WikiNavNode>[];
    for (final child in nav?.children ?? const <WikiNavNode>[]) {
      if (child.isExternal) out.add(child);
    }
    return out;
  }
}

class _SectionBlock {
  const _SectionBlock(this.title, this.docs);

  final String? title;
  final List<WikiDoc> docs;
}

class _PageRow extends StatelessWidget {
  const _PageRow({required this.doc});

  final WikiDoc doc;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final pageMeta = WikiService.instance.pageMeta(doc.pagePath);
    final description = (pageMeta?.description ?? '').isNotEmpty
        ? pageMeta!.description
        : wikiDocSummary(doc);
    return FyPressRow(
      onTap: () => openWikiPage(context, doc.pagePath, doc.title),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            doc.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14.5, color: c.ink, height: 1.4),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(12, color: c.dim, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}
