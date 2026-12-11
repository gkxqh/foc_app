import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/overhaul_provider.dart';

/// 大修登录状态管理（设置页入口）：
/// 查看/删除三个功能的「保存登录状态」（技术员统一口令 / 值班码 / 管理员账密）。
/// 删除 = 清除持久化凭据并结束对应会话，下次使用需重新登录。
class OverhaulLoginManagerPage extends StatelessWidget {
  const OverhaulLoginManagerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'SESSIONS',
      title: '大修登录状态',
      body: FyBody(
        maxWidth: 720,
        children: [
          Text(
            '技术员身份已随云上飞扬账号自动绑定，无需手动登录；'
            '现场值班与管理后台勾选「保存登录状态」后凭据保存在本机，'
            '在此删除后，下次使用需重新登录。',
            style: FyType.text(13, color: c.dim, height: 1.6),
          ),
          const SizedBox(height: 18),
          const _DutyLoginCard(),
          const SizedBox(height: 12),
          const _AdminLoginCard(),
        ],
      ),
    );
  }
}

/// 卡片共用骨架：面板 + 标题(含会话徽章) + 保存状态说明 + 删除按钮
class _LoginStateCard extends StatelessWidget {
  const _LoginStateCard({
    required this.title,
    required this.sessionActive,
    required this.sessionLabel,
    required this.saved,
    required this.savedLabel,
    required this.deleteTitle,
    required this.deleteContent,
    required this.onDelete,
  });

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
    final c = FyColors.of(context);
    return FyPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: FyType.disp(16, weight: 700, color: c.ink, height: 1.3),
                ),
              ),
              // 会话中 = 当前所在：强调色
              if (sessionActive) const FyTag('会话中', tone: FyTone.accent),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  savedLabel,
                  style: FyType.text(13, color: c.dim),
                ),
              ),
              if (sessionActive)
                Text(
                  sessionLabel,
                  style: FyType.text(13, color: c.accentInk),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FyButton(
            saved ? '删除保存的登录状态' : '未保存登录状态',
            kind: FyButtonKind.danger,
            expand: true,
            // 红色只给删除；未保存时禁用
            onPressed: saved ? onDelete : null,
          ),
        ],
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
  final ok = await showFyConfirm(
    context,
    en: 'DELETE SESSION',
    title: '删除登录状态',
    body: content,
    confirmText: '删除',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  await action();
  if (!context.mounted) return;
  HapticFeedback.mediumImpact();
  showFyToast(context, successMessage, tone: FyTone.ok);
}
