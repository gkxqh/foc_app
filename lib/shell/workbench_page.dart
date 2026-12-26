import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/service_texts.dart';
import '../core/constants/ticket_status.dart';
import '../fy/fy.dart';
import '../mascot/mascot.dart';
import '../models/ticket_model.dart';
import '../providers/auth_provider.dart';
import '../providers/config_provider.dart';
import '../providers/overhaul_provider.dart';
import '../providers/plaza_provider.dart';
import '../providers/ticket_provider.dart';
import '../providers/update_provider.dart';
import '../views/auth/login_page.dart';
import '../views/common/update_dialog.dart';
import '../views/tickets/announcement_page.dart';
import '../views/tickets/claim_plaza_page.dart';
import '../views/tickets/tickets_page.dart';
import '../views/tickets/repair_terms_page.dart';
import '../views/tickets/scan_give_page.dart';
import '../views/tickets/ticket_detail_page.dart';
import '../views/overhaul/overhaul_home_page.dart';

/// 工作台：按身份聚合“现在要处理的事”。
///
/// 所有人看到进行中的报修、公告和当前大修活动；技术员另外看到待接单、
/// 扫码接单和自己的大修维修单。启动时的配置拉取与静默更新检查也在这里触发。
class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({super.key});

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  bool _didInitialRefresh = false;
  bool _wasLoggedIn = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (!_didInitialRefresh) {
      _didInitialRefresh = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _refreshData();
        _autoCheckUpdate();
      });
    } else if (loggedIn && !_wasLoggedIn) {
      // 登录态从未登录变为已登录（登录页返回）时重新拉取
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshData();
      });
    }
    _wasLoggedIn = loggedIn;
  }

  Future<void> _refreshData() async {
    final auth = context.read<AuthProvider>();
    final config = context.read<ConfigProvider>();
    final ticket = context.read<TicketProvider>();
    final plaza = context.read<PlazaProvider>();
    await config.fetchConfig();
    if (auth.isLoggedIn && auth.user != null) {
      await Future.wait([
        ticket.fetchTickets(role: auth.user!.role, uid: auth.user!.uid),
        // 接单广场只对技术员开放，普通用户调用会 403
        if (auth.isTechnician) plaza.fetchPlaza(),
      ]);
    }
  }

  // 启动静默检查更新：只有发现「未被忽略」的新版本才弹窗，
  // 无更新/检查失败一律静默；每次启动仅此一处触发
  Future<void> _autoCheckUpdate() async {
    final update = context.read<UpdateProvider>();
    final result = await update.checkForUpdate(auto: true);
    if (!mounted || result != UpdateCheckResult.newVersion) return;
    if (update.dialogVisible) return;
    showUpdateDialog(context, fromAutoCheck: true);
  }

  OverhaulProvider? _overhaul() {
    try {
      return context.watch<OverhaulProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _open(Widget page) async {
    await pushFyPage(context, page);
    if (mounted) _refreshData();
  }

  void _openAnnouncement(ConfigProvider config) {
    final String body;
    if (config.submitTips.isNotEmpty &&
        config.globalTips.isNotEmpty &&
        config.submitTips != config.globalTips) {
      body =
          '**【最新公告】**\n\n${config.submitTips}\n\n---\n\n**【服务须知与条款】**\n\n${config.globalTips}';
    } else {
      body = config.globalTips.isNotEmpty
          ? config.globalTips
          : (config.submitTips.isNotEmpty
                ? config.submitTips
                : ServiceTexts.fallbackRepairTerms);
    }
    // 独立公告页没有「报修须知」末尾的同意复选框，去掉容易误导的勾选提示。
    // 报修流程自己的条款页仍保留原文和复选框。
    // 服务端文案里这句可能带 ** 加粗标记，一起剥掉，避免残留 **** 字面量。
    final cleaned = body.replaceAll(
      RegExp(r'\*{0,2}\s*并勾选文本末尾的复选框以继续\s*\*{0,2}'),
      '',
    );
    pushFyPage(context, AnnouncementPage(body: cleaned));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final config = context.watch<ConfigProvider>();
    final tickets = context.watch<TicketProvider>();
    final plaza = context.watch<PlazaProvider>();
    final overhaul = _overhaul();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          FyTopBar(en: 'WORKBENCH', title: '工作台', size: 24),
          // 首访三色条：贴在命令栏下方、字标区上方。工作台在 IndexedStack
          // 中保活，切栏目不重建，动画在会话内只播一次（刷新页面重播）。
          const Padding(
            padding: EdgeInsets.fromLTRB(Fy.pagePad, 10, 0, 2),
            child: FyTriStrip(),
          ),
          Expanded(
            child: _Frame(
              onRefresh: _refreshData,
              children: auth.isLoggedIn
                  ? _loggedIn(
                      auth: auth,
                      config: config,
                      tickets: tickets,
                      plaza: plaza,
                      overhaul: overhaul,
                    )
                  : _loggedOut(overhaul),
            ),
          ),
        ],
      ),
    );
  }

  /// 未登录：字标 + 登录入口。
  List<Widget> _loggedOut(OverhaulProvider? overhaul) => [
    const SizedBox(height: 24),
    FyIn(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: FyBrand(
              eyebrow: 'SICHUAN UNIVERSITY',
              en: 'FEIYANG',
              zh: '云上飞扬',
            ),
          ),
          MascotInteractive(
            MascotPose.salute,
            slot: MascotSlot.login,
            height: 118,
            semanticLabel: '飞扬娘敬礼迎宾',
          ),
        ],
      ),
    ),
    const SizedBox(height: 14),
    FyIn(
      index: 1,
      child: Text(
        '设备报修、技术员接单、线下大修、工具与知识库，都在这里。',
        style: FyType.text(13, color: FyColors.of(context).dim, height: 1.6),
      ),
    ),
    const SizedBox(height: 28),
    FyIn(
      index: 2,
      child: FyButton(
        '登录',
        large: true,
        expand: true,
        onPressed: () => _open(const LoginPage()),
      ),
    ),
    const SizedBox(height: 10),
    FyIn(
      index: 3,
      child: Center(
        child: FyMono('通行密钥 / 扫码 / 邮箱 / 手机号 · 未注册自动创建账号', size: 11),
      ),
    ),
    const SizedBox(height: 32),
    if (overhaul?.hasCurrentActivity != false)
      FyIn(
        index: 4,
        child: FyPanel(
          child: _PanelHeader(
            en: 'OVERHAUL',
            cn: '大修',
            subtitle: overhaul?.currentActivityName,
            fallbackSubtitle: '线下集中维修活动',
            action: FyButton(
              '进入',
              kind: FyButtonKind.ghost,
              onPressed: () => _open(const OverhaulHomePage()),
            ),
          ),
        ),
      ),
  ];

  List<Widget> _loggedIn({
    required AuthProvider auth,
    required ConfigProvider config,
    required TicketProvider tickets,
    required PlazaProvider plaza,
    required OverhaulProvider? overhaul,
  }) {
    final c = FyColors.of(context);
    final active = tickets.activeTickets;
    final history = tickets.historyTickets;
    final pool = plaza.tickets;
    final techOrders = overhaul?.techActiveOrders ?? const [];
    final announcement = config.submitTips.isNotEmpty
        ? config.submitTips
        : config.globalTips;

    return [
      FyIn(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: 34,
                runSpacing: 14,
                children: [
                  FyStat(
                    '${active.length}',
                    '进行中报修 · ACTIVE',
                    accent: active.isNotEmpty,
                  ),
                  if (auth.isTechnician)
                    FyStat(
                      '${pool.length}',
                      '待接单 · POOL',
                      accent: pool.isNotEmpty,
                    ),
                  if (overhaul?.isTechnicianLoggedIn == true)
                    FyStat('${techOrders.length}', '大修维修单 · OVERHAUL'),
                  FyStat('${history.length}', '历史工单 · HISTORY'),
                ],
              ),
            ),
            // 有进行中报修时右上角待机；为空时只在下方空态出现，避免两处重复
            if (active.isNotEmpty)
              MascotInteractive(
                MascotPose.stand,
                slot: MascotSlot.home,
                height: 92,
                semanticLabel: '飞扬娘在首页待机',
              ),
          ],
        ),
      ),
      const SizedBox(height: 22),

      // 主要操作：用户是报修，技术员是扫一扫
      FyIn(
        index: 1,
        child: LayoutBuilder(
          builder: (context, box) {
            // 窄屏平分一行；宽屏按内容宽靠左排开，免得按钮被拉成通栏
            final expand = box.maxWidth < 640;
            final scan = FyButton(
              '扫一扫',
              icon: Icons.qr_code_scanner,
              expand: expand,
              onPressed: () => _open(const ScanGivePage()),
            );
            final plaza = FyButton(
              '接单广场',
              kind: FyButtonKind.ghost,
              expand: expand,
              onPressed: () => _open(const ClaimPlazaPage()),
            );
            final repair = FyButton(
              '我要报修',
              icon: Icons.build_outlined,
              expand: expand,
              onPressed: config.repairFlag
                  ? () async {
                      await RepairTermsPage.openFlow(context);
                      if (mounted) _refreshData();
                    }
                  : null,
            );
            return Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              children: auth.isTechnician
                  ? [
                      if (expand) Expanded(child: scan) else scan,
                      const SizedBox(width: 10),
                      if (expand) Expanded(child: plaza) else plaza,
                    ]
                  : [if (expand) Expanded(child: repair) else repair],
            );
          },
        ),
      ),
      const SizedBox(height: 22),

      // 「首页显示公告」开关（软件设置里，技术员可关）
      if (announcement.isNotEmpty && config.showAnnouncement) ...[
        FyIn(
          index: 2,
          child: FyNotice(
            announcement,
            actionLabel: '查看须知',
            onTap: () => _openAnnouncement(config),
          ),
        ),
        const SizedBox(height: 16),
      ],

      FyPower(
        index: 1,
        child: FyPanel(
          accentEdge: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PanelHeader(
                en: 'REPAIR & TICKETS',
                cn: '报修与工单',
                action: FyButton(
                  '全部',
                  kind: FyButtonKind.ghost,
                  onPressed: () => _open(const TicketsPage()),
                ),
              ),
              if (tickets.lastError != null)
                FyNotice(
                  tickets.lastError!,
                  tone: FyTone.danger,
                  onTap: _refreshData,
                )
              else if (tickets.isLoading && active.isEmpty)
                const Column(
                  children: [
                    FySkeleton(height: 20),
                    SizedBox(height: 10),
                    FySkeleton(height: 20, width: 220),
                  ],
                )
              else if (active.isEmpty)
                FyEmpty(
                  '现在没有进行中的报修。',
                  mascot: MascotInteractive(
                    MascotPose.smile,
                    slot: MascotSlot.tickets,
                    semanticLabel: '飞扬娘：暂无报修',
                  ),
                  action: auth.isTechnician
                      ? FyButton(
                          '去接单广场看看',
                          kind: FyButtonKind.ghost,
                          onPressed: () => _open(const ClaimPlazaPage()),
                        )
                      : null,
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < active.length && i < 4; i++)
                      FyCome(
                        key: ValueKey('ticket-${active[i].id}'),
                        index: i,
                        child: _TicketRow(
                          ticket: active[i],
                          onTap: () =>
                              _open(TicketDetailPage(ticket: active[i])),
                        ),
                      ),
                  ],
                ),
              if (!tickets.isLoading && tickets.lastError == null)
                FyActionRow(
                  '历史工单',
                  meta: '${history.length} 条',
                  first: active.isEmpty,
                  onTap: () => _open(const TicketsPage(initialSegment: 1)),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),

      if (overhaul?.hasCurrentActivity != false ||
          overhaul?.isTechnicianLoggedIn == true)
        FyPower(
          index: 2,
          child: FyPanel(
            child: _PanelHeader(
              en: 'OVERHAUL',
              cn: '大修',
              subtitle: overhaul?.currentActivityName,
              fallbackSubtitle: '线下集中维修活动',
              meta: overhaul?.isTechnicianLoggedIn == true
                  ? '${techOrders.length} 张维修单'
                  : null,
              action: FyButton(
                '进入',
                kind: FyButtonKind.ghost,
                onPressed: () => _open(const OverhaulHomePage()),
              ),
            ),
          ),
        ),
      const SizedBox(height: 32),
      Center(child: FyMono('// SCU FEIYANG CLUB · FOC', color: c.dim)),
    ];
  }
}

/// 页面内容：居中限宽的一列，支持下拉刷新。
class _Frame extends StatelessWidget {
  const _Frame({required this.children, required this.onRefresh});

  final List<Widget> children;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: RefreshIndicator(
          onRefresh: onRefresh,
          color: c.accent,
          backgroundColor: c.panel,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              Fy.pagePad,
              Fy.pagePad,
              Fy.pagePad,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}

/// 面板标题行：英文眉标 + 中文标题，可带说明、右侧数字和一个操作。
class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.en,
    required this.cn,
    this.subtitle,
    this.fallbackSubtitle,
    this.meta,
    this.action,
  });

  final String en;
  final String cn;
  final String? subtitle;
  final String? fallbackSubtitle;
  final String? meta;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final text = (subtitle != null && subtitle!.isNotEmpty)
        ? subtitle!
        : fallbackSubtitle;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FyEyebrow(en, slash: true),
              const SizedBox(height: 2),
              Text(
                cn,
                style: FyType.disp(17, weight: 700, color: c.ink, height: 1.3),
              ),
              if (text != null) ...[
                const SizedBox(height: 4),
                Text(text, style: FyType.text(12, color: c.dim, height: 1.4)),
              ],
              if (meta != null) ...[
                const SizedBox(height: 6),
                FyMono(meta!, size: 13, color: c.ink),
              ],
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 12), action!],
      ],
    );
  }
}

/// 工单行：状态标签、加急标记、日期；设备与故障；编号与校区。
class _TicketRow extends StatelessWidget {
  const _TicketRow({required this.ticket, required this.onTap});

  final TicketModel ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final status = ticket.repairStatus;
    return FyPressRow(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FyTag(ticketStatusLabel(status), tone: ticketStatusTone(status)),
              if (ticket.isUrgent) ...[
                const SizedBox(width: 6),
                const FyTag('加急', tone: FyTone.accent),
              ],
              const Spacer(),
              FyMono(fyDate(ticket.createTime), size: 11),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${ticket.computerBrand} ${ticket.deviceType} / ${ticket.faultType}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              FyMono('NO.${ticket.id.padLeft(6, '0')}', size: 11),
              const SizedBox(width: 8),
              Expanded(child: FyMono(ticket.campus, size: 11, maxLines: 1)),
            ],
          ),
        ],
      ),
    );
  }
}
