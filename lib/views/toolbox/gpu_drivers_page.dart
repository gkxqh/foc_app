import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../common/app_snackbar.dart';
import '../common/responsive_center.dart';

class GpuDriversPage extends StatelessWidget {
  const GpuDriversPage({super.key});

  static const _drivers = [
    _GpuDriverItem(
      title: 'NVIDIA (N卡) 官方驱动',
      vendor: 'NVIDIA GeForce',
      desc: 'RTX 50 / 40 / 30 / 20 / GTX 系列显卡官方驱动程序，提供 Game Ready 游戏驱动与 Studio 生产力驱动。',
      tip: '推荐选择「Game Ready 驱动程序 (GRD)」，通过官网手动选择显卡型号或下载 NVIDIA App。',
      officialUrl: 'https://www.nvidia.cn/Download/index.aspx?lang=cn',
      downloadUrl: 'https://www.nvidia.cn/geforce/drivers/',
      tag: 'NVIDIA官网',
    ),
    _GpuDriverItem(
      title: 'AMD (A卡) 官方驱动',
      vendor: 'AMD Radeon',
      desc: 'Radeon RX 系列独立显卡与锐龙 Ryzen 处理器核显驱动，包含官方 Adrenalin 驱动软件套件。',
      tip: '可点击「下载 Windows 驱动程序」获取自动检测安装器，自动匹配安装最新驱动。',
      officialUrl: 'https://www.amd.com/zh-cn/support/download/drivers.html',
      downloadUrl: 'https://www.amd.com/zh-cn/support/download/drivers.html',
      tag: 'AMD官网',
    ),
    _GpuDriverItem(
      title: 'Intel (I卡) 官方驱动',
      vendor: 'Intel Arc & 核显',
      desc: '英特尔 Arc 锐炫独立显卡、酷睿处理器 Iris Xe 核显及 Wi-Fi / 蓝牙驱动程序。',
      tip: '推荐下载使用「英特尔® 驱动程序和支持助理 (DSA)」，全自动检测并一键更新官方驱动。',
      officialUrl: 'https://www.intel.cn/content/www/cn/zh/download-center/home.html',
      downloadUrl: 'https://www.intel.cn/content/www/cn/zh/support/detect.html',
      tag: 'Intel官网',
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
    showAppSnackBar(context, '已复制官网链接到剪贴板', type: SnackBarType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('显卡驱动下载'),
      ),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: _drivers.map((item) {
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

class _GpuDriverItem {
  final String title;
  final String vendor;
  final String desc;
  final String tip;
  final String officialUrl;
  final String downloadUrl;
  final String tag;

  const _GpuDriverItem({
    required this.title,
    required this.vendor,
    required this.desc,
    required this.tip,
    required this.officialUrl,
    required this.downloadUrl,
    required this.tag,
  });
}

