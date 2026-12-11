import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../fy/fy.dart';

/// 显卡驱动下载条目。
class _DriverItem {
  const _DriverItem(this.title, this.tag, this.official, this.download);

  final String title;
  final String tag;
  final String official;
  final String download;
}

const List<_DriverItem> _items = [
  _DriverItem(
    'NVIDIA (N卡) 官方驱动',
    'NVIDIA官网',
    'https://www.nvidia.cn/Download/index.aspx?lang=cn',
    'https://www.nvidia.cn/geforce/drivers/',
  ),
  _DriverItem(
    'AMD (A卡) 官方驱动',
    'AMD官网',
    'https://www.amd.com/zh-cn/support/download/drivers.html',
    'https://www.amd.com/zh-cn/support/download/drivers.html',
  ),
  _DriverItem(
    'Intel (I卡) 官方驱动',
    'Intel官网',
    'https://www.intel.cn/content/www/cn/zh/download-center/home.html',
    'https://www.intel.cn/content/www/cn/zh/support/detect.html',
  ),
];

/// 显卡驱动下载：三大厂商官方入口，优先驱动自动检测页。
class GpuDriversPage extends StatelessWidget {
  const GpuDriversPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'DRIVERS',
      title: '显卡驱动下载',
      body: FyBody(
        maxWidth: 860,
        children: [
          for (final item in _items) ...[
            _DriverCard(item: item),
            const SizedBox(height: 12),
          ],
          Text(
            '驱动尽量从厂商官网获取；第三方「一键驱动」常捆绑推广软件。',
            style: FyType.text(
              12,
              color: FyColors.of(context).dim,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.item});

  final _DriverItem item;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final hasDownload = item.download != item.official;
    return FyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  style: FyType.disp(15, weight: 700, color: c.ink),
                ),
              ),
              FyTag(item.tag),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FyButton(
                '复制链接',
                kind: FyButtonKind.ghost,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: item.official));
                  HapticFeedback.selectionClick();
                  showFyToast(context, '已复制官网链接到剪贴板', tone: FyTone.ok);
                },
              ),
              const Spacer(),
              if (hasDownload)
                FyButton(
                  '驱动下载',
                  onPressed: () => _launch(context, item.download),
                ),
              if (hasDownload) const SizedBox(width: 10),
              FyButton(
                '访问官网',
                onPressed: () => _launch(context, item.official),
              ),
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
