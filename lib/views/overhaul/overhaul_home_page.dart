import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../mascot/mascot.dart';
import '../../providers/auth_provider.dart';
import '../../providers/overhaul_provider.dart';
import 'admin/admin_page.dart';
import 'duty/station_select_page.dart';
import 'duty/workbench_page.dart';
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
    showFyToast(context, res.message ?? '自动绑定失败，请稍后重试', tone: FyTone.danger);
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

/// 现场值班 / 管理后台统一入口（v2.1.0）：凭主 App 登录态一键走 staff.auto_login。
/// 旧值班码页与管理员账密页已移除；服务端返回可用站位与自助上岗开关。
Future<void> enterOverhaulStaff(
  BuildContext context, {
  required bool forAdmin,
}) async {
  final overhaul = context.read<OverhaulProvider>();
  final auth = context.read<AuthProvider>();
  if (auth.user == null) {
    await pushFyPage(context, const LoginPage());
    if (!context.mounted) return;
    if (context.read<AuthProvider>().user == null) return;
  }

  final res = await overhaul.staffAutoLogin();
  if (!context.mounted) return;
  if (!res.success) {
    showFyToast(
      context,
      res.message ?? '一键登录失败，请稍后重试',
      tone: FyTone.danger,
    );
    return;
  }
  if (forAdmin) {
    if (overhaul.isAdmin) {
      pushFyPage(context, const AdminPage());
    } else {
      showFyToast(context, '当前账号无大修管理权限', tone: FyTone.warn);
    }
    return;
  }
  await overhaul.setDefaultRole('duty');
  if (!context.mounted) return;
  if (overhaul.isAdmin) {
    pushFyPage(context, const DutyWorkbenchPage());
    return;
  }
  final info = res.data;
  if (info != null && (info.station == null || info.station!.isEmpty)) {
    pushFyPage(
      context,
      StationSelectPage(
        stations: info.stations,
        allowSelfCheckin: info.allowSelfCheckin,
      ),
    );
    return;
  }
  pushFyPage(context, const DutyWorkbenchPage());
}

/// 大修主页（身份选择页）：
/// 当前活动横幅 → 身份入口（技术员 / 现场值班，大切角面板）→ 管理后台。
/// 选择身份后持久化记忆并绑定活动；冷启动后首次进入大修 Tab 自动进入
/// 对应工作台；右上角「切换身份」返回本页且不丢失登录状态。
class OverhaulHomePage extends StatefulWidget {
  const OverhaulHomePage({super.key});

  @override
  State<OverhaulHomePage> createState() => _OverhaulHomePageState();
}

class _OverhaulHomePageState extends State<OverhaulHomePage> {
  bool _resolving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_initialize());
    });
  }

  /// 点击「大修」统一收口：未登录先弹主 App 登录，登录后识别身份并按身份显示入口。
  Future<void> _initialize() async {
    final overhaul = context.read<OverhaulProvider>();
    if (!overhaul.restored) await overhaul.restoreSession();
    if (!mounted) return;

    if (context.read<AuthProvider>().user == null) {
      await pushFyPage(context, const LoginPage());
      if (!mounted) return;
      if (context.read<AuthProvider>().user == null) return; // 用户未完成登录
      await overhaul.syncAuthAndActivity();
      if (!mounted) return;
    }

    await _resolveIdentity();
    if (!mounted) return;
    await _autoEnterOverhaul();
  }

  /// 识别技术员 / 管理员身份：各自走一键登录判定，非该身份或后端未就绪时静默跳过，
  /// 不影响所有已登录用户都可见的「我是现场值班」入口。
  Future<void> _resolveIdentity() async {
    final overhaul = context.read<OverhaulProvider>();
    setState(() => _resolving = true);
    try {
      if (overhaul.technician == null) {
        final res = await overhaul.technicianAutoLogin();
        if (res.statusCode == 403) await overhaul.resetDefaultRole();
      }
      if (overhaul.staff == null) {
        await overhaul.staffAutoLogin();
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final tech = overhaul.technician;
    final staff = overhaul.staff;
    final isAdmin = staff?.role == 'admin';

    // 入口按身份收口：
    // 技术员 → 技术员 + 现场值班；干事 → 仅现场值班；
    // 管理员 → 管理后台 + 现场值班；兼有则全部显示。
    final entries = <Widget>[
      if (tech != null) ...[
        _RoleEntry(
          icon: Icons.engineering_outlined,
          title: '我是技术员',
          busy: overhaul.techBinding,
          onTap: () => enterOverhaulTechWorkbench(context),
        ),
        const SizedBox(height: 12),
      ],
      _RoleEntry(
        icon: Icons.military_tech_outlined,
        title: '我是现场值班',
        onTap: _enterDuty,
      ),
      if (isAdmin) ...[
        const SizedBox(height: 12),
        _RoleEntry(
          icon: Icons.admin_panel_settings_outlined,
          title: '管理后台',
          onTap: () => enterOverhaulStaff(context, forAdmin: true),
        ),
      ],
    ];

    return FyPage(
      en: 'OVERHAUL',
      title: '飞扬大修',
      body: FyBody(
        maxWidth: 860,
        onRefresh: () => overhaul.syncAuthAndActivity(),
        children: [
          _ActivityBanner(overhaul: overhaul),
          // 活动横幅和身份选择之间留足呼吸空间
          const SizedBox(height: 32),
          FySection(
            en: 'IDENTITY',
            cn: '选择你的身份',
            first: true,
            children: [
              if (_resolving) ...[
                const FyProgress(),
                const SizedBox(height: 12),
              ],
              ...entries,
            ],
          ),
          const SizedBox(height: 28),
          Center(
            child: MascotInteractive(
              MascotPose.salute,
              slot: MascotSlot.overhaul,
              height: 140,
              semanticLabel: '大修页的飞扬娘，点击互动',
            ),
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
        await _enterDuty();
      case OverhaulAutoEnter.dutyExpired:
        showFyToast(context, '值班登录已失效，请重新选择身份一键上岗', tone: FyTone.warn);
      case OverhaulAutoEnter.needTechBind:
        if (context.read<AuthProvider>().user == null) {
          await pushFyPage(context, const LoginPage());
          if (!mounted) return;
          if (context.read<AuthProvider>().user == null) return;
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

  /// 现场值班：admin 或已完成站位上岗直接进工作台，否则走 staff.auto_login 校验站位
  Future<void> _enterDuty() async {
    final overhaul = context.read<OverhaulProvider>();
    if (overhaul.isStaffLoggedIn && overhaul.hasDutyStationCheckedIn) {
      _navigate(context, const DutyWorkbenchPage());
      return;
    }
    await enterOverhaulStaff(context, forAdmin: false);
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
    this.busy = false,
  });

  final IconData icon;
  final String title;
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
