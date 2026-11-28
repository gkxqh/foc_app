import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/overhaul_provider.dart';
import '../common/app_snackbar.dart';
import 'admin/admin_login_page.dart';
import 'admin/admin_page.dart';
import 'duty/duty_login_page.dart';
import 'duty/workbench_page.dart';
import 'owner_query_page.dart';
import '../auth/login_page.dart';
import 'tech/tech_workbench_page.dart';

/// 技术员工作台统一入口(大修主页卡片与 Tab 自动进入共用):
/// 主 App 已登录 → 直接自动绑定并进入;
/// 主 App 未登录 → 弹主 App 登录页,登录完成后自动继续绑定并进入。
Future<void> enterOverhaulTechWorkbench(BuildContext context) async {
  final overhaul = context.read<OverhaulProvider>();
  final auth = context.read<AuthProvider>();
  await overhaul.setDefaultRole('tech');
  if (!context.mounted) return;

  Future<void> bindAndEnter() async {
    final res = await overhaul.technicianAutoLogin();
    if (!context.mounted) return;
    if (res.success) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const TechWorkbenchPage()),
      );
      return;
    }
    // 非技术员账号（403）不保留身份记忆；其余原因保留以便登录后自动进入
    if (res.statusCode == 403) {
      await overhaul.resetDefaultRole();
      if (!context.mounted) return;
    }
    showAppSnackBar(
      context,
      res.message ?? '自动绑定失败，请稍后重试',
      type: SnackBarType.error,
    );
  }

  if (auth.user != null) {
    await bindAndEnter();
    return;
  }
  // 主 App 未登录：弹出登录页（登录页登录成功后自行 pop，此处接续）
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const LoginPage()),
  );
  if (!context.mounted) return;
  if (context.read<AuthProvider>().user == null) return; // 用户未完成登录
  await bindAndEnter();
}

/// 大修主页（身份选择页）：
/// 当前活动横幅 → 身份二选一（技术员/现场值班，大按钮）→ 更多服务
/// （机主查询/管理后台，次级小卡）。
/// 选择身份后持久化记忆并绑定活动；冷启动后首次进入大修 Tab 自动进入
/// 对应工作台；右上角「切换身份」返回本页且不丢失登录状态。
class OverhaulHomePage extends StatefulWidget {
  const OverhaulHomePage({super.key});

  @override
  State<OverhaulHomePage> createState() => _OverhaulHomePageState();
}

class _OverhaulHomePageState extends State<OverhaulHomePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_autoEnterOverhaul());
    });
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final tech = overhaul.technician;
    final staff = overhaul.staff;
    // 技术员身份依赖主 App 登录(自动绑定);主 App 未登录时不显示徽章,
    // 点击将引导弹主 App 登录页。值班/管理员会话独立,不受影响。
    final appLoggedIn = context.watch<AuthProvider>().user != null;

    return Scaffold(
      appBar: AppBar(title: const Text('飞扬大修')),
      body: RefreshIndicator(
        onRefresh: () => overhaul.syncAuthAndActivity(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _ActivityBanner(overhaul: overhaul),
            const SizedBox(height: AppSpacing.lg),
            const _SectionDivider('选择你的身份'),
            const SizedBox(height: AppSpacing.md),
            _RoleCard(
              icon: Icons.engineering_rounded,
              color: AppTheme.primaryBlue,
              title: '我是技术员',
              badgeText: tech != null && appLoggedIn
                  ? '已登录：${tech.displayName}'
                  : null,
              busy: overhaul.techBinding,
              onTap: () => enterOverhaulTechWorkbench(context),
            ),
            const SizedBox(height: AppSpacing.md),
            _RoleCard(
              icon: Icons.military_tech_rounded,
              color: AppTheme.warningOrange,
              title: '我是现场值班',
              badgeText: staff != null ? '已登录' : null,
              onTap: _enterDuty,
            ),
            const SizedBox(height: AppSpacing.lg),
            const _SectionDivider('更多服务'),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _MinorCard(
                    icon: Icons.person_search_rounded,
                    color: AppTheme.accentColor,
                    title: '机主查询',
                    onTap: () => _navigate(context, const OwnerQueryPage()),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _MinorCard(
                    icon: Icons.admin_panel_settings_rounded,
                    color: const Color(0xFF8E6BB1),
                    title: '管理后台',
                    badgeText: staff?.role == 'admin' ? '已登录' : null,
                    onTap: () => _navigate(
                      context,
                      staff?.role == 'admin'
                          ? const AdminPage()
                          : const AdminLoginPage(),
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

  /// 从首页/活动页入口卡进入时,与 Tab 入口一致:按记忆身份自动进入
  /// 对应工作台(决策统一在 OverhaulProvider.prepareAutoEnter)。
  Future<void> _autoEnterOverhaul() async {
    final overhaul = context.read<OverhaulProvider>();
    if (!overhaul.restored) await overhaul.restoreSession();
    if (!mounted) return;
    switch (overhaul.prepareAutoEnter()) {
      case OverhaulAutoEnter.tech:
        _navigate(context, const TechWorkbenchPage());
      case OverhaulAutoEnter.duty:
        _navigate(context, const DutyWorkbenchPage());
      case OverhaulAutoEnter.dutyExpired:
        showAppSnackBar(
          context,
          '值班登录已失效，请重新选择身份或登录值班码',
          type: SnackBarType.warning,
        );
      case OverhaulAutoEnter.needTechBind:
        if (context.read<AuthProvider>().user == null) {
          showAppSnackBar(
            context,
            '请先登录云上飞扬账号，技术员身份将自动绑定',
            type: SnackBarType.info,
          );
          return;
        }
        final res = await overhaul.technicianAutoLogin();
        if (!mounted) return;
        if (res.success) {
          _navigate(context, const TechWorkbenchPage());
          return;
        }
        if (res.statusCode == 403) {
          await overhaul.resetDefaultRole();
          if (!mounted) return;
        }
        showAppSnackBar(
          context,
          res.message ?? '自动绑定失败，请稍后重试',
          type: SnackBarType.error,
        );
      case OverhaulAutoEnter.none:
        break;
    }
  }

  void _navigate(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  /// 现场值班：点击即记忆身份；staff 会话有效直接进，否则进值班码登录页
  Future<void> _enterDuty() async {
    final overhaul = context.read<OverhaulProvider>();
    await overhaul.setDefaultRole('duty');
    if (!mounted) return;
    if (overhaul.isStaffLoggedIn) {
      _navigate(context, const DutyWorkbenchPage());
      return;
    }
    _navigate(context, const DutyLoginPage());
  }
}

/// 居中分隔标题（细线夹文字）
class _SectionDivider extends StatelessWidget {
  const _SectionDivider(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            text,
            style: AppText.captionSm.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 2,
            ),
          ),
        ),
        const Expanded(child: Divider(height: 1)),
      ],
    );
  }
}

/// 当前活动横幅
class _ActivityBanner extends StatelessWidget {
  const _ActivityBanner({required this.overhaul});

  final OverhaulProvider overhaul;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: dark
              ? [
                  AppTheme.primaryBlue.withValues(alpha: 0.35),
                  AppTheme.primaryDark.withValues(alpha: 0.25),
                ]
              : [
                  AppTheme.primaryBlue,
                  AppTheme.primaryDark,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.modal),
        boxShadow: AppShadow.glow(AppTheme.primaryBlue),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available_rounded,
                  color: Colors.white, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '当前活动',
                style: AppText.captionSm.copyWith(color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            overhaul.currentActivityName ?? '暂无进行中的大修活动',
            style: AppText.heading.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// 身份主按钮（大卡）：图标 + 标题，登录徽章浮于右上角
class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.badgeText,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? badgeText;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Material(
          color: dark
              ? color.withValues(alpha: 0.10)
              : color.withValues(alpha: 0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.modal),
            side: BorderSide(color: color.withValues(alpha: 0.35)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xxl,
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.modal),
                    ),
                    child: Icon(icon, color: color, size: 30),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Text(title, style: AppText.titleXl),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (badgeText != null)
          Positioned(
            top: AppSpacing.sm,
            right: AppSpacing.md,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 2,
              ),
              constraints: const BoxConstraints(maxWidth: 200),
              decoration: BoxDecoration(
                color: AppTheme.accentColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadius.badge),
              ),
              child: Text(
                badgeText!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentColor,
                ),
              ),
            ),
          ),
        if (busy)
          const Positioned.fill(
            child: ColoredBox(
              color: Colors.black26,
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }
}

/// 次级入口小卡（机主查询/管理后台）
class _MinorCard extends StatelessWidget {
  const _MinorCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.badgeText,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? badgeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).cardTheme.color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.modal),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.lg + 4,
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(title, style: AppText.title),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.badge),
                  ),
                  child: Text(
                    badgeText!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accentColor,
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
