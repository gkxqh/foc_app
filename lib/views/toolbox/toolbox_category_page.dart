import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../fy/fy.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/toolbox_service.dart';

/// 分类工具清单：本地过滤搜索，行内直接复制/打开链接。
class ToolboxCategoryPage extends StatefulWidget {
  const ToolboxCategoryPage({super.key, required this.category});

  final ToolCategory category;

  @override
  State<ToolboxCategoryPage> createState() => _ToolboxCategoryPageState();
}

class _ToolboxCategoryPageState extends State<ToolboxCategoryPage> {
  String _keyword = '';

  @override
  Widget build(BuildContext context) {
    final items = ToolboxService()
        .getItemsByCategory(widget.category)
        .where(_matches)
        .toList();
    return FyPage(
      en: 'TOOLS',
      title: widget.category.label,
      body: FyBody(
        maxWidth: 860,
        children: [
          FySearchField(
            hint: '搜索此分类下的工具或标签...',
            onChanged: (v) => setState(() => _keyword = v),
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const FyEmpty('未找到匹配软件', subtitle: '尝试换个关键词搜索。')
          else
            for (final item in items) ...[
              _ToolCard(item: item),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  bool _matches(ToolboxItem item) {
    if (_keyword.isEmpty) return true;
    final k = _keyword.toLowerCase();
    if (item.name.toLowerCase().contains(k)) return true;
    if (item.desc.toLowerCase().contains(k)) return true;
    return item.tags.any((t) => t.toLowerCase().contains(k));
  }
}

/// 工具卡片：名称 + 开源标记 + 标签 + 说明，底部复制/下载/官网。
class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.item});

  final ToolboxItem item;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final hasDownload =
        item.downloadUrl != null && item.downloadUrl != item.officialUrl;
    return FyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: FyType.disp(15, weight: 700, color: c.ink),
                ),
              ),
              if (item.isFoss) const FyTag('开源'),
            ],
          ),
          const SizedBox(height: 8),
          Text(item.desc, style: FyType.text(13, color: c.ink2, height: 1.5)),
          if (item.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [for (final tag in item.tags) FyTag('#$tag')],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              FyButton(
                '复制官网',
                kind: FyButtonKind.ghost,
                onPressed: () => _copy(context, item.officialUrl),
              ),
              const Spacer(),
              if (hasDownload)
                FyButton(
                  '下载页',
                  onPressed: () => _launch(context, item.downloadUrl!),
                ),
              if (hasDownload) const SizedBox(width: 10),
              FyButton(
                '访问官网',
                onPressed: () => _launch(context, item.officialUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context, String url) {
    Clipboard.setData(ClipboardData(text: url));
    HapticFeedback.selectionClick();
    showFyToast(context, '已复制官网链接', tone: FyTone.ok);
  }

  Future<void> _launch(BuildContext context, String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null) {
      if (context.mounted) {
        showFyToast(context, '无效的链接', tone: FyTone.danger);
      }
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showFyToast(context, '无法打开系统浏览器，已复制链接', tone: FyTone.warn);
      await Clipboard.setData(ClipboardData(text: raw));
    }
  }
}
