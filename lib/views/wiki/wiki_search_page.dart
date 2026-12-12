import 'dart:async';

import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/wiki_model.dart';
import '../../services/wiki_service.dart';
import 'wiki_navigation.dart';
import 'wiki_widgets.dart';

/// 阅读器内可随时唤起的全站检索页。
class WikiSearchPage extends StatefulWidget {
  const WikiSearchPage({super.key});

  @override
  State<WikiSearchPage> createState() => _WikiSearchPageState();
}

class _WikiSearchPageState extends State<WikiSearchPage> {
  final WikiService _service = WikiService.instance;
  final TextEditingController _ctrl = TextEditingController();

  List<WikiDoc>? _docs;
  String? _error;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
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

  void _onChanged(String _) {
    _debounce?.cancel();
    if (_ctrl.text.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _query = _ctrl.text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'WIKI SEARCH',
      title: '检索',
      // 搜索框固定在顶部而不是 footer：聚焦时不需要把底部输入框滚进视口，
      // Web 上也少了键盘/焦点引起的整页位移
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: FySearchField(
              controller: _ctrl,
              onChanged: _onChanged,
              hint: '搜索全站文章',
              autofocus: true,
            ),
          ),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final c = FyColors.of(context);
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
    if (_query.isEmpty) {
      return FyBody(
        children: [
          const SizedBox(height: 40),
          FyEmpty('搜索知识库', subtitle: '输入症状、软件名或关键词，例如「蓝屏」「校园网」'),
          const SizedBox(height: 12),
          Center(
            child: FyMono(
              '${docs.where((d) => d.isListable && !d.hasAnchor).length} PAGES INDEXED',
              size: 10,
              spacing: 2,
              color: c.dim,
            ),
          ),
        ],
      );
    }
    return FyBody(
      children: [
        WikiSearchResults(
          result: searchWikiGroups(docs, _query),
          query: _query,
          onOpen: (page, heading) => openWikiPage(
            context,
            page.pagePath,
            page.title,
            heading: heading,
          ),
        ),
      ],
    );
  }
}
