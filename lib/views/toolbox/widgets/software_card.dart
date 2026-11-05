import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/toolbox_item_model.dart';
import '../../common/app_snackbar.dart';

class SoftwareCard extends StatelessWidget {
  final ToolboxItem item;

  const SoftwareCard({super.key, required this.item});

  Future<void> _openUrl(BuildContext context, String urlStr) async {
    final uri = Uri.tryParse(urlStr);
    if (uri == null) {
      showAppSnackBar(context, '无效的链接地址', type: SnackBarType.error);
      return;
    }
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        showAppSnackBar(context, '无法打开系统浏览器，已复制链接', type: SnackBarType.warning);
        _copyUrl(context, urlStr, '链接');
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(context, '打开失败，已复制链接到剪贴板', type: SnackBarType.warning);
        _copyUrl(context, urlStr, '链接');
      }
    }
  }

  void _copyUrl(BuildContext context, String url, String label) {
    Clipboard.setData(ClipboardData(text: url));
    showAppSnackBar(context, '已复制 $label 到剪贴板', type: SnackBarType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：标题与标签
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.name,
                              style: AppText.titleSm,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (item.isFoss) ...[
                            const SizedBox(width: AppSpacing.xs),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.accentColor.withValues(
                                  alpha: isDark ? 0.25 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(AppRadius.badge),
                              ),
                              child: Text(
                                '开源',
                                style: AppText.micro.copyWith(
                                  color: AppTheme.accentColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.desc,
                        style: AppText.caption.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            if (item.tags.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: item.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.badge),
                    ),
                    child: Text(
                      '#$tag',
                      style: AppText.micro.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],

            if (item.detail != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(AppRadius.badge),
                ),
                child: Text(
                  item.detail!,
                  style: AppText.captionSm.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                    height: 1.4,
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            const SizedBox(height: 6),

            // 操作栏
            IntrinsicHeight(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 14),
                    label: const Text(
                      '复制官网',
                      style: AppText.captionSm,
                      maxLines: 1,
                      softWrap: false,
                    ),
                    onPressed: () => _copyUrl(context, item.officialUrl, '官网链接'),
                  ),
                  if (item.downloadUrl != null) ...[
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 14),
                      label: const Text(
                        '下载页',
                        style: AppText.captionSm,
                        maxLines: 1,
                        softWrap: false,
                      ),
                      onPressed: () => _openUrl(context, item.downloadUrl!),
                    ),
                  ],
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 34),
                    ),
                    icon: const Icon(Icons.open_in_browser_rounded, size: 14),
                    label: const Text(
                      '访问官网',
                      style: AppText.captionSm,
                      maxLines: 1,
                      softWrap: false,
                    ),
                    onPressed: () => _openUrl(context, item.officialUrl),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

