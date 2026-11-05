import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../common/app_snackbar.dart';
import '../common/responsive_center.dart';

class OsImagesPage extends StatelessWidget {
  const OsImagesPage({super.key});

  static const _images = [
    _OsImageItem(
      title: '微软官方 Windows 11 原版镜像',
      desc: '微软官方介质创建工具 (MediaCreationTool) 与 Windows 11 多版本合一官方 ISO 光盘映像。',
      tip: '安装时可使用 Rufus 一键去除 TPM 2.0 及联网要求。',
      officialUrl: 'https://www.microsoft.com/zh-cn/software-download/windows11',
      downloadUrl: 'https://www.microsoft.com/zh-cn/software-download/windows11',
      tag: '微软官方',
    ),
    _OsImageItem(
      title: '微软官方 Windows 10 原版 ISO',
      desc: '微软官方 Windows 10 镜像下载与启动盘制作工具，适合老旧配置电脑平稳运行。',
      tip: '官方原厂纯净无广告，推荐 64 位家庭版或专业版。',
      officialUrl: 'https://www.microsoft.com/zh-cn/software-download/windows10',
      downloadUrl: 'https://www.microsoft.com/zh-cn/software-download/windows10',
      tag: '微软官方',
    ),
    _OsImageItem(
      title: 'NEXT ITeLLYou (MSDN我告诉你)',
      desc: '国内最权威的原版系统与软件磁链站。提供 MSDN 纯净原版 Windows 镜像与历史版本检索。',
      tip: '所有镜像均提供微软原厂 SHA-1 校验码，支持迅雷/BT 满速下载。',
      officialUrl: 'https://next.itellyou.cn/',
      downloadUrl: 'https://next.itellyou.cn/',
      tag: '知名纯净镜像站',
    ),
  ];

  Future<void> _openUrl(BuildContext context, String urlStr) async {
    final uri = Uri.tryParse(urlStr);
    if (uri == null) {
      showAppSnackBar(context, '无效的链接', type: SnackBarType.error);
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _copyUrl(BuildContext context, String urlStr) {
    Clipboard.setData(ClipboardData(text: urlStr));
    showAppSnackBar(context, '已复制链接到剪贴板', type: SnackBarType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('原版系统镜像'),
      ),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: _images.map((item) {
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              color: colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(AppRadius.badge),
                          ),
                          child: Text(
                            item.tag,
                            style: AppText.micro.copyWith(
                              color: AppTheme.accentColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.desc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.thumb),
                      ),
                      child: Text(
                        item.tip,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('复制链接'),
                          onPressed: () => _copyUrl(context, item.officialUrl),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                          label: const Text('访问官网'),
                          onPressed: () => _openUrl(context, item.officialUrl),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _OsImageItem {
  final String title;
  final String desc;
  final String tip;
  final String officialUrl;
  final String downloadUrl;
  final String tag;

  const _OsImageItem({
    required this.title,
    required this.desc,
    required this.tip,
    required this.officialUrl,
    required this.downloadUrl,
    required this.tag,
  });
}

