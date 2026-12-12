import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import 'wiki_reading_path_page.dart';
import 'wiki_reader_page.dart';

/// 统一的 Wiki 页打开入口：阅读路径走原生页，其余走 Markdown 阅读器。
/// [heading] 是目标小节标题，用于检索结果/TOC 跳转。
Future<void> openWikiPage(
  BuildContext context,
  String path,
  String title, {
  String? heading,
}) {
  if (path == 'reading-path/') {
    return pushFyPage(context, const WikiReadingPathPage());
  }
  return pushFyPage(
    context,
    WikiReaderPage(path: path, title: title, heading: heading),
  );
}
