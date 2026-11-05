import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/navigation_provider.dart';
import '../common/app_snackbar.dart';
import '../common/confirm_dialog.dart';
import '../common/responsive_center.dart';

class NavSettingsPage extends StatelessWidget {
  const NavSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final auth = context.watch<AuthProvider>();
    final nav = context.watch<NavigationProvider>();
    final items = nav.getItems(auth.isTechnician);

    return Scaffold(
      appBar: AppBar(
        title: const Text('底栏菜单编辑'),
        actions: [
          TextButton(
            onPressed: () async {
              final confirmed = await showConfirmDialog(
                context,
                title: '恢复默认设置',
                content: '确定要将底栏菜单顺序和显示状态恢复为默认吗？',
                confirmText: '恢复默认',
              );
              if (confirmed == true) {
                if (!context.mounted) return;
                await context.read<NavigationProvider>().resetToDefault();
                if (!context.mounted) return;
                showAppSnackBar(
                  context,
                  '已恢复默认底栏菜单',
                  type: SnackBarType.success,
                );
              }
            },
            child: const Text('恢复默认'),
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: ReorderableListView.builder(
          buildDefaultDragHandles: false, // 彻底关闭系统默认的右侧整条拖拽层，彻底消除遮挡
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          itemCount: items.length,
          // ignore: deprecated_member_use
          onReorder: (oldIndex, newIndex) {
            context
                .read<NavigationProvider>()
                .reorder(oldIndex, newIndex, auth.isTechnician);
          },
          itemBuilder: (context, index) {
            final item = items[index];

            return Card(
              key: ValueKey(item.id),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              color: colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    // 左侧唯一拖拽手柄
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.md),
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: colorScheme.outline,
                          size: 22,
                        ),
                      ),
                    ),
                    // 图标
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        item.selectedIcon,
                        size: 22,
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    // 菜单标题（无说明文字、无必选标志，极度清爽）
                    Expanded(
                      child: Text(
                        item.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // 右侧开关：核心项置灰，无任何拖拽遮挡
                    Switch(
                      value: item.isVisible,
                      onChanged: item.isRequired
                          ? null
                          : (val) async {
                              final success = await context
                                  .read<NavigationProvider>()
                                  .toggleVisibility(item.id, val);
                              if (!success && context.mounted) {
                                showAppSnackBar(
                                  context,
                                  '该页面为核心功能，不可隐藏',
                                  type: SnackBarType.warning,
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
