import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../fy/fy.dart';

/// 静态镜像下载条目。
class _ImageItem {
  const _ImageItem(this.title, this.tag, this.desc, this.tip, this.url);

  final String title;
  final String tag;
  final String desc;
  final String tip;
  final String url;
}

const List<_ImageItem> _items = [
  _ImageItem(
    '微软官方 Windows 11 原版镜像',
    '微软官方',
    '微软官方下载页，版本最新最全。',
    '安装时可使用 Rufus 一键去除 TPM 2.0 及联网要求。',
    'https://www.microsoft.com/zh-cn/software-download/windows11',
  ),
  _ImageItem(
    '微软官方 Windows 10 原版 ISO',
    '微软官方',
    '官方原厂纯净无广告，推荐 64 位家庭版或专业版。',
    'Windows 10 已进入维护期，新装机建议优先 Windows 11。',
    'https://www.microsoft.com/zh-cn/software-download/windows10',
  ),
  _ImageItem(
    'NEXT ITeLLYou (MSDN我告诉你)',
    '知名纯净镜像站',
    '所有镜像均提供微软原厂 SHA-1 校验码。',
    '支持迅雷/BT 满速下载，老版本系统与语言包也能找到。',
    'https://next.itellyou.cn/',
  ),
];

/// 原版系统镜像：官方与可信镜像站下载入口。
class OsImagesPage extends StatelessWidget {
  const OsImagesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'IMAGES',
      title: '原版系统镜像',
      body: FyBody(
        maxWidth: 860,
        children: [
          for (final item in _items) ...[
            _ImageCard(item: item),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({required this.item});

  final _ImageItem item;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  style: FyType.disp(
                    15,
                    weight: 700,
                    color: c.ink,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FyTag(item.tag),
            ],
          ),
          const SizedBox(height: 8),
          Text(item.desc, style: FyType.text(13, color: c.ink2, height: 1.5)),
          const SizedBox(height: 10),
          FyPanel(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_outlined, size: 15, color: c.mark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.tip,
                    style: FyType.text(12, color: c.dim, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FyButton(
                '复制链接',
                kind: FyButtonKind.ghost,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: item.url));
                  HapticFeedback.selectionClick();
                  showFyToast(context, '已复制链接到剪贴板', tone: FyTone.ok);
                },
              ),
              const Spacer(),
              FyButton('访问官网', onPressed: () => _launch(context, item.url)),
            ],
          ),
        ],
      ),
    );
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
