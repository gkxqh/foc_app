import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/overhaul_provider.dart';
import '../common/app_snackbar.dart';
import '../common/confirm_dialog.dart';

/// 大修登录状态管理（设置页入口）：
/// 查看/删除三个功能的「保存登录状态」（技术员统一口令 / 值班码 / 管理员账密）。
/// 删除 = 清除持久化凭据并结束对应会话，下次使用需重新登录。
class OverhaulLoginManagerPage extends StatelessWidget {
  const OverhaulLoginManagerPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('大修登录状态')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            '技术员身份已随云上飞扬账号自动绑定，无需手动登录；'
            '现场值班与管理后台勾选「保存登录状态」后凭据保存在本机，'
            '在此删除后，下次使用需重新登录。',
            style: AppText.caption.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _DutyLoginCard(),
          const _AdminLoginCard(),
        ],
      ),
    );
  }
}

/// 卡片共用骨架：图标 + 标题(含会话徽章) + 保存状态说明 + 删除按钮
class _LoginStateCard extends StatelessWidget {
  const _LoginStateCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.sessionActive,
    required this.sessionLabel,
    required this.saved,
    required this.savedLabel,
    required this.deleteTitle,
    required this.deleteContent,
    required this.onDelete,
  });

  final IconData icon;
  final Color color;
  final String title;
  final bool sessionActive;
  final String sessionLabel;
  final bool saved;
  final String savedLabel;
  final String deleteTitle;
  final String deleteContent;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(title, style: AppText.title),
                  ),
                  if (sessionActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accentColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(AppRadius.badge),
                      ),
                      child: const Text(
                        '会话中',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.accentColor,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      savedLabel,
                      style: AppText.captionSm.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (sessionActive)
                    Text(
                      sessionLabel,
                      style: AppText.captionSm.copyWith(
                        color: AppTheme.accentColor,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: saved ? onDelete : null,
                  style: saved
                      ? OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                        )
                      : null,
                  child: Text(
                    saved ? '删除保存的登录状态' : '未保存登录状态',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DutyLoginCard extends StatelessWidget {
  const _DutyLoginCard();

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final saved = overhaul.dutySaved;
    const deleteContent = '将清除本机保存的值班码，'
        '下次打开 App 进入现场值班时需重新输入值班码。确定删除？';
    return _LoginStateCard(
      icon: Icons.badge_rounded,
      color: AppTheme.warningOrange,
      title: '现场值班',
      sessionActive: overhaul.isStaffLoggedIn && !overhaul.isAdmin,
      sessionLabel: overhaul.isStaffLoggedIn && !overhaul.isAdmin
          ? '当前：${overhaul.staff?.displayName ?? '-'}'
          : '',
      saved: saved,
      savedLabel: saved ? '已保存登录状态（值班码）' : '未保存登录状态',
      deleteTitle: '删除值班码登录状态',
      deleteContent: deleteContent,
      onDelete: () => _confirmDelete(
        context,
        deleteContent,
        () => overhaul.clearDutyLoginState(),
        '值班码登录状态已删除',
      ),
    );
  }
}

class _AdminLoginCard extends StatelessWidget {
  const _AdminLoginCard();

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final saved = overhaul.adminSaved;
    const deleteContent = '将清除本机保存的管理员账号密码，'
        '下次打开 App 进入管理后台时需重新登录。确定删除？';
    return _LoginStateCard(
      icon: Icons.admin_panel_settings_rounded,
      color: const Color(0xFF8E6BB1),
      title: '管理后台',
      sessionActive: overhaul.isAdmin,
      sessionLabel:
          overhaul.isAdmin ? '当前：${overhaul.staff?.displayName ?? '-'}' : '',
      saved: saved,
      savedLabel: saved
          ? '已保存登录状态（${overhaul.adminSavedUsername ?? ''}）'
          : '未保存登录状态',
      deleteTitle: '删除管理员登录状态',
      deleteContent: deleteContent,
      onDelete: () => _confirmDelete(
        context,
        deleteContent,
        () => overhaul.clearAdminLoginState(),
        '管理员登录状态已删除',
      ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  String content,
  Future<void> Function() action,
  String successMessage,
) async {
  final ok = await showConfirmDialog(
    context,
    title: '删除登录状态',
    content: content,
    danger: true,
  );
  if (!ok || !context.mounted) return;
  await action();
  if (!context.mounted) return;
  HapticFeedback.mediumImpact();
  showAppSnackBar(context, successMessage, type: SnackBarType.success);
}
