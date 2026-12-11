import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../fy/fy.dart';

/// 公告/条款共用的 Markdown 样式：正文系统黑体，标题宽拉丁，引用条左缘强调色。
MarkdownStyleSheet fyMarkdownStyle(BuildContext context) {
  final c = FyColors.of(context);
  return MarkdownStyleSheet(
    p: FyType.text(14, color: c.ink, height: 1.6),
    h1: FyType.disp(20, weight: 700, color: c.ink),
    h2: FyType.disp(17, weight: 700, color: c.ink),
    h3: FyType.disp(15, weight: 700, color: c.ink),
    blockquote: FyType.text(13, color: c.ink2),
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: c.accent, width: 3)),
    ),
    code: FyType.mono(12, color: c.ink),
    listBullet: FyType.text(14, color: c.ink, height: 1.6),
  );
}

/// 公告与服务须知：Markdown 正文，支持选中复制。
class AnnouncementPage extends StatelessWidget {
  const AnnouncementPage({super.key, required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'NOTICE',
      title: '公告与服务须知',
      body: FyBody(
        children: [
          MarkdownBody(
            data: body,
            selectable: true,
            styleSheet: fyMarkdownStyle(context),
          ),
        ],
      ),
    );
  }
}
