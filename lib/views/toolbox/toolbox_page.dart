import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/toolbox_service.dart';
import '../common/app_snackbar.dart';
import '../common/responsive_center.dart';
import 'gpu_drivers_page.dart';
import 'network_diag_page.dart';
import 'os_images_page.dart';
import 'toolbox_category_page.dart';
import 'toolbox_commands_page.dart';

class ToolboxPage extends StatelessWidget {
  const ToolboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('工具箱'),
      ),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          children: [
            // 分类 1: 装机与引导
            _ToolSection(
              title: '装机与引导',
              items: [
                _ToolEntryData(
                  name: '原版镜像',
                  icon: Icons.album_outlined,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const OsImagesPage()),
                    );
                  },
                ),
                _ToolEntryData(
                  name: '微PE工具',
                  icon: Icons.usb_rounded,
                  onTap: () => _openItemDetail(context, 'wepe'),
                ),
                _ToolEntryData(
                  name: 'Ventoy',
                  icon: Icons.dashboard_customize_outlined,
                  onTap: () => _openItemDetail(context, 'ventoy'),
                ),
                _ToolEntryData(
                  name: 'Rufus',
                  icon: Icons.flash_on_rounded,
                  onTap: () => _openItemDetail(context, 'rufus'),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.lg),

            // 分类 2: 必备运行库
            _ToolSection(
              title: '必备运行库',
              items: [
                _ToolEntryData(
                  name: 'VC++合集',
                  icon: Icons.extension_outlined,
                  onTap: () => _openItemDetail(context, 'msvc_runtime'),
                ),
                _ToolEntryData(
                  name: 'DirectX修复',
                  icon: Icons.build_outlined,
                  onTap: () => _openItemDetail(context, 'directx_official'),
                ),
                _ToolEntryData(
                  name: '.NET运行时',
                  icon: Icons.layers_outlined,
                  onTap: () => _openItemDetail(context, 'dotnet_runtime'),
                ),
                _ToolEntryData(
                  name: '全部运行库',
                  icon: Icons.apps_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ToolboxCategoryPage(
                          category: ToolCategory.runtimes,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.lg),

            // 分类 3: 实用软件
            _ToolSection(
              title: '实用软件',
              items: [
                _ToolEntryData(
                  name: '图吧工具箱',
                  icon: Icons.handyman_outlined,
                  onTap: () => _openItemDetail(context, 'tbtool'),
                ),
                _ToolEntryData(
                  name: '7-Zip解压',
                  icon: Icons.folder_zip_outlined,
                  onTap: () => _openItemDetail(context, '7zip'),
                ),
                _ToolEntryData(
                  name: 'Geek卸载',
                  icon: Icons.delete_sweep_outlined,
                  onTap: () => _openItemDetail(context, 'geek_uninstaller'),
                ),
                _ToolEntryData(
                  name: 'Everything',
                  icon: Icons.search_rounded,
                  onTap: () => _openItemDetail(context, 'everything'),
                ),
                _ToolEntryData(
                  name: '显卡驱动',
                  icon: Icons.memory_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const GpuDriversPage(),
                      ),
                    );
                  },
                ),
                _ToolEntryData(
                  name: '更多软件',
                  icon: Icons.more_horiz_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ToolboxCategoryPage(
                          category: ToolCategory.software,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.lg),

            // 分类 4: 诊断与排障
            _ToolSection(
              title: '诊断与排障',
              items: [
                if (!kIsWeb)
                  _ToolEntryData(
                    name: '本机网络检查',
                    icon: Icons.wifi_tethering_rounded,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NetworkDiagPage(),
                        ),
                      );
                    },
                  ),
                _ToolEntryData(
                  name: '排障命令',
                  icon: Icons.terminal_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ToolboxCommandsPage(),
                      ),
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  void _openItemDetail(BuildContext context, String itemId) {
    final service = ToolboxService();
    final item = service.getAllItems().firstWhere(
      (i) => i.id == itemId,
      orElse: () => service.getAllItems().first,
    );
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      backgroundColor: colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (item.isFoss)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.accentColor.withValues(alpha: 0.15),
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
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  item.desc,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (item.detail != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      item.detail!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                // 按钮栏：复制官网、访问官网，若有下载页则给出下载页按钮
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            visualDensity: VisualDensity.compact,
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: item.officialUrl));
                            Navigator.pop(ctx);
                            showAppSnackBar(
                              context,
                              '已复制官网链接',
                              type: SnackBarType.success,
                            );
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.copy_rounded, size: 14),
                              SizedBox(width: 4),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '复制官网',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: AppText.captionSm,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      if (item.downloadUrl != null &&
                          item.downloadUrl != item.officialUrl) ...[
                        Expanded(
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () async {
                              Navigator.pop(ctx);
                              final uri = Uri.parse(item.downloadUrl!);
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            },
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.download_rounded, size: 14),
                                SizedBox(width: 4),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '下载页',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AppText.captionSm,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            visualDensity: VisualDensity.compact,
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final uri = Uri.parse(item.officialUrl);
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.open_in_browser_rounded, size: 14),
                              SizedBox(width: 4),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '访问官网',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: AppText.captionSm,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ToolEntryData {
  final String name;
  final IconData icon;
  final VoidCallback onTap;

  const _ToolEntryData({
    required this.name,
    required this.icon,
    required this.onTap,
  });
}

/// Material 3 分类部分
class _ToolSection extends StatelessWidget {
  final String title;
  final List<_ToolEntryData> items;

  const _ToolSection({
    required this.title,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
            childAspectRatio: 0.80,
          ),
          itemBuilder: (context, index) {
            final entry = items[index];
            return _M3ToolCard(entry: entry);
          },
        ),
      ],
    );
  }
}

/// 纯正 Material 3 功能入口卡片
class _M3ToolCard extends StatelessWidget {
  final _ToolEntryData entry;

  const _M3ToolCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: entry.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  entry.icon,
                  size: 24,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                entry.name,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
