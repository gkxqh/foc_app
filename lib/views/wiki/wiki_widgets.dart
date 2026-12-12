import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';

/// 检索命中高亮：大小写不敏感，命中段用强调色加粗。
class WikiHighlightText extends StatelessWidget {
  const WikiHighlightText({
    super.key,
    required this.text,
    required this.query,
    required this.style,
    this.maxLines = 2,
  });

  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty || text.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final lower = text.toLowerCase();
    final needle = q.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;
    while (true) {
      final i = lower.indexOf(needle, start);
      if (i == -1) break;
      if (i > start) spans.add(TextSpan(text: text.substring(start, i)));
      spans.add(
        TextSpan(
          text: text.substring(i, i + q.length),
          style: style.copyWith(
            color: FyColors.of(context).accentInk,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = i + q.length;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 检索结果列表：按页面分组，页面标题 + 摘要 + 可跳转的小节 chip。
class WikiSearchResults extends StatelessWidget {
  const WikiSearchResults({
    super.key,
    required this.result,
    required this.query,
    required this.onOpen,
  });

  final WikiSearchResult result;
  final String query;
  final void Function(WikiDoc page, String? heading) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyMono(
          '${result.groups.length} PAGES · ${result.totalHits} HITS · $query',
          size: 11,
          spacing: 2,
          color: c.dim,
        ),
        const SizedBox(height: 10),
        if (result.groups.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 48),
            child: FyEmpty('没有找到相关内容', subtitle: '换个关键词试试，比如「蓝屏」「校园网」'),
          )
        else
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in result.groups) ...[
                  FyPressRow(
                    onTap: () => onOpen(group.page, null),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        WikiHighlightText(
                          text: group.page.title,
                          query: query,
                          maxLines: 2,
                          style: FyType.text(14.5, weight: 600, color: c.ink),
                        ),
                        if (group.snippet.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          WikiHighlightText(
                            text: group.snippet,
                            query: query,
                            maxLines: 2,
                            style: FyType.text(12.5, color: c.dim, height: 1.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (group.sections.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final section in group.sections.take(3))
                            FyChip(
                              section.doc.title,
                              selected: false,
                              onTap: (_) =>
                                  onOpen(group.page, section.doc.title),
                            ),
                          if (group.sections.length > 3)
                            FyMono(
                              '+${group.sections.length - 3} 节',
                              size: 10,
                              color: c.dim,
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        if (result.truncated) ...[
          const SizedBox(height: 14),
          Center(
            child: FyMono(
              '仅显示前 ${result.limit} 个页面，请补充关键词',
              size: 10.5,
              spacing: 1,
              color: c.dim,
            ),
          ),
        ],
      ],
    );
  }
}
