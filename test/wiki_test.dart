import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/core/constants/api_constants.dart';
import 'package:foc_app/core/network/api_client.dart';
import 'package:foc_app/models/wiki_model.dart';
import 'package:foc_app/services/wiki_service.dart';

/// 索引夹具：缩略自真实 wiki 索引的结构（含锚点条目 / 零宽空格 / tags 隐藏段）
const _indexFixture = {
  'config': {
    'lang': ['zh'],
  },
  'docs': [
    {
      'location': '',
      'title': '飞扬\u200b Wiki',
      'text': '',
      'tags': ['站\u200b点'],
    },
    {'location': '#wiki', 'title': '飞扬\u200b Wiki', 'text': '', 'tags': []},
    {
      'location': 'handbook/',
      'title': '故障\u200b速查',
      'text': '<p>遇到\u200b问题\u200b先看\u200b这里</p>',
      'tags': ['故障\u200b排查'],
    },
    {
      'location': 'handbook/blue-screen/',
      'title': '电脑\u200b蓝屏\u200b怎么办',
      'text': '<p>蓝屏\u200b先记下\u200b错误\u200b代码，再查\u200b最近\u200b装过\u200b的\u200b驱动。</p>',
      'tags': ['蓝屏'],
    },
    {
      'location': 'handbook/blue-screen/#code',
      'title': '蓝屏\u200b代码',
      'text': '<p>0x124 常\u200b见于\u200b硬件。</p>',
      'tags': [],
    },
    {
      'location': 'network/',
      'title': '校园\u200b网\u200b接入',
      'text': '<p>认证\u200b地址。</p>',
      'tags': [],
    },
    {'location': 'tags/', 'title': '标签\u200b索引', 'text': '', 'tags': []},
    {
      'location': 'tags/#tag:故障排查',
      'title': '故障\u200b排查',
      'text': '',
      'tags': [],
    },
    {'location': 'intro/', 'title': '关于\u200b Wiki', 'text': '', 'tags': []},
  ],
};

List<WikiDoc> _docs() => (_indexFixture['docs'] as List)
    .map((d) => WikiDoc.fromJson(Map<String, dynamic>.from(d as Map)))
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiClient().init();
    await ApiClient().clearToken();
  });

  group('WikiDoc', () {
    test('零宽空格剥除、锚点拆分', () {
      final doc = _docs()[3];
      expect(doc.title, '电脑蓝屏怎么办');
      expect(doc.pagePath, 'handbook/blue-screen/');
      expect(doc.hasAnchor, isFalse);
      expect(_docs()[4].hasAnchor, isTrue);
      expect(_docs()[4].pagePath, 'handbook/blue-screen/');
    });

    test('栏目归属：handbook/network/intro；tags 与锚点条目不可列出', () {
      final docs = _docs();
      expect(docs[3].section?.en, 'HARDWARE');
      expect(docs[5].section?.en, 'NETWORK');
      expect(docs[8].section?.en, 'ABOUT');
      expect(docs[6].isListable, isFalse, reason: 'tags/ 隐藏');
      expect(docs[7].isListable, isFalse);
      expect(docs[1].isListable, isFalse, reason: '# 锚点条目隐藏');
      expect(docs[0].isListable, isFalse, reason: '根页隐藏');
    });

    test('栏目清单只含整页并保持导航顺序', () {
      final docs = _docs();
      final hardware = docsOfSection(docs, docs[3].section!);
      expect(hardware.map((d) => d.location), [
        'handbook/',
        'handbook/blue-screen/',
      ]);
    });
  });

  group('searchWikiDocs', () {
    test('标题命中优先于正文命中', () {
      final hits = searchWikiDocs(_docs(), '蓝屏');
      expect(hits.first.rank, 0, reason: '标题含蓝屏的排最前');
      expect(hits.length, 2, reason: '锚点条目与 tags 不进检索');
    });

    test('标签命中给中间档', () {
      final hits = searchWikiDocs(_docs(), '故障排查');
      expect(hits, isNotEmpty);
      expect(hits.first.rank, 1);
    });

    test('正文命中给摘要窗口', () {
      final hits = searchWikiDocs(_docs(), '驱动');
      expect(hits, hasLength(1));
      expect(hits.first.rank, 2);
      expect(hits.first.snippet, contains('驱动'));
      expect(hits.first.snippet, isNot(contains('<p>')), reason: '摘要去 HTML 标签');
    });

    test('空查询返回空、大小写不敏感', () {
      expect(searchWikiDocs(_docs(), ''), isEmpty);
      expect(searchWikiDocs(_docs(), '  '), isEmpty);
      expect(searchWikiDocs(_docs(), 'WIKI').map((h) => h.doc.location), [
        'intro/',
      ]);
    });
  });

  group('searchWikiGroups', () {
    test('同页的小节命中合并成一组', () {
      final result = searchWikiGroups(_docs(), '蓝屏');
      expect(result.groups, hasLength(1));
      expect(result.groups.first.page.pagePath, 'handbook/blue-screen/');
      expect(result.groups.first.sections, hasLength(1));
      expect(result.totalHits, 2);
      expect(result.truncated, isFalse);
    });

    test('无命中返回空组', () {
      final result = searchWikiGroups(_docs(), '不存在的关键词');
      expect(result.groups, isEmpty);
      expect(result.totalHits, 0);
    });
  });

  group('front matter / attr_list / headings', () {
    test('front matter 解析 title/tags/updated/owners', () {
      const md = '''---
title: "硬件检测"
description: 用工具检查硬件
owners: [maintenance-team]
tags:
  - 硬件
  - 工具
updated: 2026-12-07
---

# 正文
''';
      final parsed = splitWikiFrontMatter(md);
      expect(parsed.data['title'], '硬件检测');
      expect(parsed.data['description'], '用工具检查硬件');
      expect(parsed.data['tags'], ['硬件', '工具']);
      expect(parsed.data['updated'], '2026-12-07');
      expect(parsed.body, startsWith('# 正文'));
    });

    test('attr_list 后缀剥掉，普通花括号保留', () {
      const md = '''## 01 基础篇 { .fy-stage-heading }
[开始阅读 →](handbook/x.md){ .md-button .md-button--primary }
保留 {1, 2} 这样的文本
''';
      final out = stripWikiAttrList(md);
      expect(out, contains('## 01 基础篇'));
      expect(out, contains('[开始阅读 →](handbook/x.md)'));
      expect(out, contains('保留 {1, 2} 这样的文本'));
      expect(out, isNot(contains('.md-button')));
    });

    test('标题解析忽略代码块，TOC key 按层计数', () {
      const md = '''# 页标题
## 第一节
```bash
## 不是标题
```
### 小节
## 第二节
''';
      final headings = parseWikiHeadings(md);
      expect(headings.map((h) => h.title), ['页标题', '第一节', '小节', '第二节']);
      expect(headings[1].level, 2);
      expect(headings[2].level, 3);
    });
  });

  group('WikiManifest', () {
    test('解析 nav/pages，路径归一，orderedPages 按导航顺序', () {
      final manifest = WikiManifest.fromJson({
        'generated': '2026-12-12T00:00:00+00:00',
        'nav': [
          {
            'title': '硬件与维修',
            'children': [
              {'title': '故障速查', 'path': 'handbook/'},
              {
                'title': '日常保养',
                'children': [
                  {'title': '蓝屏', 'path': 'handbook/blue-screen/'},
                ],
              },
              {'title': '论坛', 'url': 'https://forum.feiyang.ac.cn'},
            ],
          },
        ],
        'pages': {
          'handbook/': {
            'title': '故障速查',
            'description': '症状索引',
            'tags': ['故障排查'],
            'updated': '2026-12-06',
            'sourceDir': 'handbook/',
          },
          'handbook/blue-screen/': {
            'title': '电脑蓝屏怎么办',
            'sourceDir': 'handbook/',
          },
        },
      });
      expect(manifest.page('handbook/blue-screen')?.title, '电脑蓝屏怎么办');
      expect(manifest.page('handbook/blue-screen')?.sourceDir, 'handbook/');
      expect(manifest.page('handbook/')?.updated, '2026-12-06');
      expect(manifest.orderedPages.map((p) => p.path), [
        'handbook/',
        'handbook/blue-screen/',
      ]);
      expect(manifest.section('硬件与维修'), isNotNull);
    });

    test('索引回退：只生成一级栏目，页面元信息来自索引', () {
      final manifest = WikiManifest.fromIndex(_docs());
      expect(manifest.nav, isNotEmpty);
      expect(manifest.page('handbook/blue-screen/')?.title, '电脑蓝屏怎么办');
      expect(manifest.page('handbook/blue-screen/')?.sourceDir, isNull);
    });
  });

  group('sanitizeWikiPath', () {
    test('合法路径归一为尾斜杠目录', () {
      expect(WikiService.sanitizeWikiPath('handbook/'), 'handbook/');
      expect(WikiService.sanitizeWikiPath('handbook'), 'handbook/');
      expect(
        WikiService.sanitizeWikiPath('/network/ping-browser'),
        'network/ping-browser/',
      );
    });

    test('非法输入一律拒绝', () {
      expect(WikiService.sanitizeWikiPath(''), isNull);
      expect(WikiService.sanitizeWikiPath('../config'), isNull);
      expect(WikiService.sanitizeWikiPath('a?b'), isNull);
      expect(WikiService.sanitizeWikiPath('a#b'), isNull);
      expect(WikiService.sanitizeWikiPath('a\\b'), isNull);
      expect(WikiService.sanitizeWikiPath('HANDBOOK'), isNull);
      expect(WikiService.sanitizeWikiPath('a b'), isNull);
    });
  });

  group('WikiService', () {
    test('loadIndex：网络成功解析并落盘；再次调用走会话缓存', () async {
      final body = jsonEncode(_indexFixture);
      ApiClient().debugUseAdapter(_CountingAdapter(body, 200));
      final service = WikiService.instance;

      final docs = await service.loadIndex();
      expect(docs, hasLength(9));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('wiki_index_cache'), isNotNull, reason: '索引落盘供离线');

      final second = await service.loadIndex();
      expect(identical(docs, second), isTrue, reason: '会话缓存复用同一实例');
    });

    test('loadIndex：网络失败回退落盘缓存；无缓存才抛 WikiException', () async {
      final service = WikiService.instance;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'wiki_index_cache',
        jsonEncode(_indexFixture['docs']),
      );

      ApiClient().debugUseAdapter(_CountingAdapter('nope', 503));
      final docs = await service.loadIndex();
      expect(docs, hasLength(9), reason: '离线回退');

      await prefs.remove('wiki_index_cache');
      await expectLater(
        service.loadIndex(force: true),
        throwsA(isA<WikiException>()),
      );
    });

    test('loadSource：成功缓存页面源，网络失败回退缓存（LRU 有界）', () async {
      final service = WikiService.instance;
      final prefs = await SharedPreferences.getInstance();

      ApiClient().debugUseAdapter(_CountingAdapter('# page-one', 200));
      final md = await service.loadSource('handbook/');
      expect(md.markdown, contains('page-one'));
      expect(md.offline, isFalse);
      expect(prefs.getString('wiki_src_handbook_'), contains('page-one'));

      // 断网后同一页面回退缓存
      ApiClient().debugUseAdapter(_CountingAdapter('gone', 500));
      final cached = await service.loadSource('handbook/');
      expect(cached.markdown, contains('page-one'));
      expect(cached.offline, isTrue);

      // LRU 界限：塞满后最旧的被逐出
      ApiClient().debugUseAdapter(_CountingAdapter('# page', 200));
      for (var i = 0; i < 10; i++) {
        await service.loadSource('page$i/');
      }
      final list = prefs.getStringList('wiki_src_cache_list') ?? [];
      expect(list.length, lessThanOrEqualTo(8));
    });

    test('loadSource：非法路径直接拒绝，不发请求', () async {
      final service = WikiService.instance;
      final adapter = _CountingAdapter('', 200);
      ApiClient().debugUseAdapter(adapter);
      await expectLater(
        service.loadSource('../secret'),
        throwsA(isA<WikiException>()),
      );
      expect(adapter.requests, 0, reason: '非法路径不应触网');
    });

    test('hasPage：索引内页面 true（容忍无尾斜杠），未收录 false', () async {
      ApiClient().debugUseAdapter(
        _CountingAdapter(jsonEncode(_indexFixture), 200),
      );
      final service = WikiService.instance;
      expect(await service.hasPage('handbook/blue-screen/'), isTrue);
      expect(await service.hasPage('handbook/blue-screen'), isTrue);
      expect(await service.hasPage('no-such-page/'), isFalse);
      expect(await service.hasPage('../secret'), isFalse);
    });
  });

  group('prepareWikiMarkdown', () {
    test('剥 front matter，正文保留', () {
      const md = '---\ntitle: 故障速查\nupdated: 2026-12-06\n---\n\n# 故障速查\n';
      expect(prepareWikiMarkdown(md), startsWith('# 故障速查'));
    });

    test('无 front matter 原样通过', () {
      expect(prepareWikiMarkdown('# t\n'), '# t\n');
    });

    test('提示块转引用：带标题', () {
      const md = '!!! tip "装机建议"\n    建议内容第一行\n\n正文';
      final out = prepareWikiMarkdown(md);
      expect(out, contains('> **装机建议**'));
      expect(out, contains('> 建议内容第一行'));
      expect(out, contains('正文'));
      expect(out, isNot(contains('!!!')));
    });

    test('提示块转引用：无标题用类型名，空行不断块', () {
      const md = '!!! warning\n    第一行\n\n    第二段\n';
      final out = prepareWikiMarkdown(md);
      expect(out, contains('> **Warning**'));
      expect(out, contains('> 第一行'));
      expect(out, contains('> 第二段'));
    });

    test('正文里的 !!! 行内文本不被误转（非行首）', () {
      const md = '这是行内 !!! note 文本\n';
      expect(prepareWikiMarkdown(md), md);
    });
  });

  group('wikiSourceDirCandidates', () {
    test('普通页面：父目录在前，页面目录兜底', () {
      expect(
        wikiSourceDirCandidates('handbook/diagnostics-and-stress-tools/'),
        ['handbook/', 'handbook/diagnostics-and-stress-tools/'],
      );
    });

    test('目录首页（docs/x/index.md）：页面目录是第二候选', () {
      expect(wikiSourceDirCandidates('handbook/'), ['', 'handbook/']);
    });

    test('根页与无尾斜杠输入归一', () {
      expect(wikiSourceDirCandidates(''), ['']);
      expect(wikiSourceDirCandidates('handbook'), ['', 'handbook/']);
    });

    test('图片 ../images 在父目录基准下解析到站点 /images', () {
      final wiki = Uri.parse('${ApiConstants.wikiOrigin}/');
      final ref = Uri.parse('../images/manual/hdtune-health.jpg');
      final targets = wikiSourceDirCandidates(
        'handbook/diagnostics-and-stress-tools/',
      ).map((dir) => wiki.resolve('/$dir').resolveUri(ref)).toList();
      expect(targets.first.path, '/images/manual/hdtune-health.jpg');
      expect(targets.last.path, '/handbook/images/manual/hdtune-health.jpg');
    });
  });

  test('服务端同规则：服务端拒绝的路径客户端也拒绝（抽查）', () {
    for (final bad in ['..%2f', 'UPPER/', 'a?b', './x']) {
      expect(WikiService.sanitizeWikiPath(bad), isNull, reason: bad);
    }
  });

  group('最近浏览', () {
    test('首次写入不是对 const 空列表做修改', () async {
      // 回归：recents() 曾经返回 const []，touchRecent 对它 insert 会抛
      // UnsupportedError 并被空 catch 吞掉，导致最近浏览永远为空。
      SharedPreferences.setMockInitialValues({});
      final service = WikiService.instance;
      await service.touchRecent('handbook/', '故障速查');
      final list = await service.recents();
      expect(list, hasLength(1));
      expect(list.first.path, 'handbook/');
      expect(list.first.title, '故障速查');
    });

    test('重复写入去重且最近一条在最前', () async {
      SharedPreferences.setMockInitialValues({});
      final service = WikiService.instance;
      await service.touchRecent('handbook/', '故障速查');
      await service.touchRecent('network/', '校园网接入');
      await service.touchRecent('handbook/', '故障速查');
      final list = await service.recents();
      expect(list.map((e) => e.path), ['handbook/', 'network/']);
    });
  });
}

class _CountingAdapter implements HttpClientAdapter {
  _CountingAdapter(this.body, this.status);
  final String body;
  final int status;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      body,
      status,
      // 一律纯文本：与真实端点（text/markdown / text/html）一致；
      // JSON 响应的解码由 ApiClient 的 _handleResponse 兜底
      headers: {
        Headers.contentTypeHeader: ['text/plain'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
