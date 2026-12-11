import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import '../../providers/overhaul_provider.dart';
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
      pushFyPage(context, const TechWorkbenchPage());
      return;
    }
    // 非技术员账号（403）不保留身份记忆；其余原因保留以便登录后自动进入
    if (res.statusCode == 403) {
      await overhaul.resetDefaultRole();
      if (!context.mounted) return;
    }
    showFyToast(
      context,
      res.message ?? '自动绑定失败，请稍后重试',
      tone: FyTone.danger,
    );
  }

  if (auth.user != null) {
    await bindAndEnter();
    return;
  }
  // 主 App 未登录：弹出登录页（登录页登录成功后自行 pop，此处接续）
  await pushFyPage(context, const LoginPage());
  if (!context.mounted) return;
  if (context.read<AuthProvider>().user == null) return; // 用户未完成登录
  await bindAndEnter();
}

/// 大修主页（身份选择页）：
/// 当前活动横幅 → 身份二选一（技术员/现场值班，大切角面板）→ 更多服务
/// （机主查询/管理后台，次级切角面板）。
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

    return FyPage(
      en: 'OVERHAUL',
      title: '飞扬大修',
      body: FyBody(
        maxWidth: 860,
        onRefresh: () => overhaul.syncAuthAndActivity(),
        children: [
          _ActivityBanner(overhaul: overhaul),
          FySection(
            en: 'IDENTITY',
            cn: '选择你的身份',
            first: true,
            children: [
              _RoleEntry(
                icon: Icons.engineering_outlined,
                title: '我是技术员',
                badgeText: tech != null && appLoggedIn
                    ? '已登录：${tech.displayName}'
                    : null,
                busy: overhaul.techBinding,
                onTap: () => enterOverhaulTechWorkbench(context),
              ),
              const SizedBox(height: 12),
              _RoleEntry(
                icon: Icons.military_tech_outlined,
                title: '我是现场值班',
                badgeText: staff != null ? '已登录' : null,
                onTap: _enterDuty,
              ),
            ],
          ),
          FySection(
            en: 'MORE SERVICES',
            cn: '更多服务',
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _MinorEntry(
                      icon: Icons.person_search_outlined,
                      title: '机主查询',
                      onTap: () => _navigate(context, const OwnerQueryPage()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MinorEntry(
                      icon: Icons.admin_panel_settings_outlined,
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
        ],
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
        showFyToast(
          context,
          '值班登录已失效，请重新选择身份或登录值班码',
          tone: FyTone.warn,
        );
      case OverhaulAutoEnter.needTechBind:
        if (context.read<AuthProvider>().user == null) {
          showFyToast(
            context,
            '请先登录云上飞扬账号，技术员身份将自动绑定',
            tone: FyTone.accent,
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
        showFyToast(
          context,
          res.message ?? '自动绑定失败，请稍后重试',
          tone: FyTone.danger,
        );
      case OverhaulAutoEnter.none:
        break;
    }
  }

  void _navigate(BuildContext context, Widget page) {
    pushFyPage(context, page);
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

/// 当前活动横幅：大块切角面板，活动名用宽体粗字，无活动时斜线纹空场。
class _ActivityBanner extends StatelessWidget {
  const _ActivityBanner({required this.overhaul});

  final OverhaulProvider overhaul;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final name = overhaul.currentActivityName;
    return FyPanel(
      cut: true,
      padding: const EdgeInsets.all(18),
      child: name == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyPair('ACTIVE', '当前活动'),
                const SizedBox(height: 12),
                FyHatch(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        FyMono('NO ACTIVITY', spacing: 2, color: c.dim),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '暂无进行中的大修活动',
                            style: FyType.text(14, color: c.dim),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyPair('ACTIVE', '当前活动'),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    name,
                    style: FyType.disp(24, weight: 700, color: c.ink),
                  ),
                ),
              ],
            ),
    );
  }
}

/// 可按下的大切角面板：按下时底色转次级面板色（同 FyButton 的按压语言）。
/// [busy] 时禁用并显示机械进度。
class _RoleEntry extends StatefulWidget {
  const _RoleEntry({
    required this.icon,
    required this.title,
    required this.onTap,
    this.badgeText,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String? badgeText;
  final VoidCallback onTap;
  final bool busy;

  @override
  State<_RoleEntry> createState() => _RoleEntryState();
}

class _RoleEntryState extends State<_RoleEntry> {
  bool _pressed = false;

  bool get _enabled => !widget.busy;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final badge = widget.badgeText;
    return Semantics(
      button: true,
      enabled: _enabled,
      child: Opacity(
        opacity: _enabled ? 1 : 0.55,
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: FyCutBorder.click()),
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: _pressed ? c.panel2 : c.panel),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: FyCutBorder.click(
                        side: BorderSide(color: c.rule, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _enabled ? widget.onTap : null,
                  onHighlightChanged: _enabled
                      ? (v) => setState(() => _pressed = v)
                      : null,
                  splashFactory: NoSplash.splashFactory,
                  highlightColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 22,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(widget.icon, size: 26, color: c.ink2),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                widget.title,
                                style: FyType.disp(
                                  18,
                                  weight: 700,
                                  color: c.ink,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (badge != null) FyTag(badge, tone: FyTone.accent),
                          ],
                        ),
                        if (widget.busy) ...[
                          const SizedBox(height: 14),
                          const FyProgress(),
                        ],
                      ],
                    ),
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

/// 次级入口小面板（机主查询/管理后台）。
class _MinorEntry extends StatefulWidget {
  const _MinorEntry({
    required this.icon,
    required this.title,
    required this.onTap,
    this.badgeText,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final String? badgeText;

  @override
  State<_MinorEntry> createState() => _MinorEntryState();
}

class _MinorEntryState extends State<_MinorEntry> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final badge = widget.badgeText;
    return Semantics(
      button: true,
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: FyCutBorder.click()),
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: _pressed ? c.panel2 : c.panel),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: FyCutBorder.click(
                      side: BorderSide(color: c.rule, width: 2),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (v) => setState(() => _pressed = v),
                splashFactory: NoSplash.splashFactory,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Icon(widget.icon, size: 20, color: c.ink2),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: FyType.text(14, weight: 600, color: c.ink),
                        ),
                      ),
                      if (badge != null) FyTag(badge, tone: FyTone.accent),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
