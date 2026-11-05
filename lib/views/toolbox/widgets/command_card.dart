import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/toolbox_item_model.dart';
import '../../common/app_snackbar.dart';

class CommandCard extends StatelessWidget {
  final TroubleshootCommand cmd;

  const CommandCard({super.key, required this.cmd});

  void _copyCommand(BuildContext context) {
    Clipboard.setData(ClipboardData(text: cmd.command));
    showAppSnackBar(
      context,
      cmd.requireAdmin ? '已复制命令！请在【管理员终端】中粘贴运行' : '已复制命令到剪贴板',
      type: SnackBarType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final isNotice = cmd.riskLevel == CommandRiskLevel.notice;
    final riskColor = isNotice ? AppTheme.warningOrange : AppTheme.accentColor;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：标题与权限/风险徽章
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    cmd.title,
                    style: AppText.titleSm,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                // 风险徽章
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: isDark ? 0.25 : 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.badge),
                  ),
                  child: Text(
                    cmd.riskLevel.label,
                    style: AppText.micro.copyWith(
                      color: riskColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (cmd.requireAdmin) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryBlue.withValues(alpha: isDark ? 0.25 : 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.badge),
                    ),
                    child: Text(
                      '管理员',
                      style: AppText.micro.copyWith(
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              cmd.description,
              style: AppText.caption.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // 命令行代码块
            InkWell(
              onTap: () => _copyCommand(context),
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFF2B2D30),
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    const Text(
                      '> ',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        color: AppTheme.accentColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Expanded(
                      child: SelectionArea(
                        child: Text(
                          cmd.command,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            color: Color(0xFFECEFF1),
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Tooltip(
                      message: '点击复制',
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.copy_rounded,
                          size: 14,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.sm),
            // 操作步骤小指引
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.help_outline_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    cmd.steps,
                    style: AppText.micro.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

