import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/service_texts.dart';
import '../../core/constants/ticket_status.dart';
import '../../core/layout/window_class.dart';
import '../../fy/fy.dart';
import '../../models/ticket_model.dart';
import '../../models/tech_stats_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/ticket_provider.dart';
import '../auth/login_page.dart';
import 'announcement_page.dart';
import 'claim_plaza_page.dart';
import 'repair_terms_page.dart';
import 'scan_give_page.dart';
import 'ticket_detail_page.dart';

/// 报修与工单：全量工单列表。进行中 / 已结束两段，宽屏列表-详情双栏；
/// 技术员另有接单广场、扫码接单入口和技术员英雄榜。
class TicketsPage extends StatefulWidget {
  const TicketsPage({super.key, this.initialSegment = 0});

  /// 0 进行中、1 已结束（历史工单入口落在这里）
  final int initialSegment;

  @override
  State<TicketsPage> createState() => _TicketsPageState();
}

class _TicketsPageState extends State<TicketsPage> {
  late int _segment = widget.initialSegment.clamp(0, 1);
  int? _selectedId; // 宽屏双栏右栏当前展示的工单
  bool _didInitialRefresh = false;
  bool _wasLoggedIn = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (!_didInitialRefresh) {
      _didInitialRefresh = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshData();
      });
    } else if (loggedIn && !_wasLoggedIn) {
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
    await config.fetchConfig();
    if (auth.isTechnician && config.showTechRank) {
      // 榜单失败静默（fetchTopTech 内部清空），不阻塞工单刷新
      await config.fetchTopTech();
    }
    if (auth.isLoggedIn && auth.user != null) {
      await ticket.fetchTickets(role: auth.user!.role, uid: auth.user!.uid);
    }
  }

  void _openDetail(TicketModel ticket) async {
    final twoPane = useTwoPane(context);
    if (twoPane) {
      setState(() => _selectedId = int.tryParse(ticket.id));
      return;
    }
    await pushFyPage(context, TicketDetailPage(ticket: ticket));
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
    pushFyPage(context, AnnouncementPage(body: body));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final config = context.watch<ConfigProvider>();
    final tickets = context.watch<TicketProvider>();
    final narrow = MediaQuery.sizeOf(context).width < 480;
    final twoPane = useTwoPane(context);
    final isLoggedIn = auth.isLoggedIn;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          FyTopBar(
            en: 'REPAIR & TICKETS',
            title: '报修与工单',
            size: narrow ? 20 : 24,
            // 从服务页/我的/工作台推入进来，能返回时给返回键
            leading: ModalRoute.of(context)?.canPop == true
                ? FyIconButton(
                    icon: Icons.arrow_back,
                    label: '返回',
                    onTap: () => Navigator.maybePop(context),
                  )
                : null,
            actions: [
              if (isLoggedIn && auth.isTechnician) ...[
                FyIconButton(
                  icon: Icons.qr_code_scanner,
                  label: '扫一扫',
                  onTap: () => _openScan(),
                ),
                FyIconButton(
                  icon: Icons.work_outline,
                  label: '接单广场',
                  onTap: () => _openClaimPlaza(),
                ),
              ],
            ],
          ),
          if (!twoPane)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: FySegmented(
                options: const ['进行中', '已结束'],
                current: _segment,
                onChanged: (i) => setState(() {
                  _segment = i;
                  _selectedId = null;
                }),
              ),
            ),
          Expanded(
            child: twoPane
                ? _twoPane(auth, config, tickets)
                : _single(auth, config, tickets),
          ),
        ],
      ),
    );
  }

  Widget _single(
    AuthProvider auth,
    ConfigProvider config,
    TicketProvider tickets,
  ) {
    final c = FyColors.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: RefreshIndicator(
          onRefresh: _refreshData,
          color: c.accent,
          backgroundColor: c.panel,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: _body(auth, config, tickets, twoPane: false),
          ),
        ),
      ),
    );
  }

  Widget _twoPane(
    AuthProvider auth,
    ConfigProvider config,
    TicketProvider tickets,
  ) {
    // 双栏：左列表右详情。选择是暂态的（本地状态），工单刷新后按 id 重选
    final active = tickets.activeTickets;
    final history = tickets.historyTickets;
    final pool = _segment == 0 ? active : history;
    TicketModel? selected;
    for (final t in pool) {
      if (t.id == '${_selectedId ?? ''}') selected = t;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          flex: 5,
          child: RefreshIndicator(
            onRefresh: _refreshData,
            color: FyColors.of(context).accent,
            backgroundColor: FyColors.of(context).panel,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 32),
              children: _body(auth, config, tickets, twoPane: true),
            ),
          ),
        ),
        VerticalDivider(width: 1, color: FyColors.of(context).rule),
        Expanded(
          flex: 7,
          child: selected == null
              ? _placeholder('选择工单查看详情', '在左侧选择一个工单')
              : TicketDetailView(
                  // 状态或凭证变化时强制重建，详情体不监听全局列表
                  key: ValueKey(
                    Object.hash(
                      selected.id,
                      selected.repairStatus,
                      selected.completeImageUrl,
                    ),
                  ),
                  ticket: selected,
                  onFinished: () {
                    setState(() => _selectedId = null);
                    _refreshData();
                  },
                ),
        ),
      ],
    );
  }

  List<Widget> _body(
    AuthProvider auth,
    ConfigProvider config,
    TicketProvider tickets, {
    required bool twoPane,
  }) {
    final c = FyColors.of(context);
    final isLoggedIn = auth.isLoggedIn;
    if (!isLoggedIn) {
      return [
        const SizedBox(height: 24),
        FyEmpty(
          '登录后可以看到你的工单。',
          action: FyButton('登录', onPressed: _openLogin),
        ),
      ];
    }

    final active = tickets.activeTickets;
    final history = tickets.historyTickets;
    final pool = _segment == 0 ? active : history;

    return [
      // 公告（技术员可在软件设置里关闭）
      if (config.showAnnouncement &&
          (config.submitTips.isNotEmpty || config.globalTips.isNotEmpty)) ...[
        FyNotice(
          config.submitTips.isNotEmpty ? config.submitTips : config.globalTips,
          actionLabel: '查看',
          onTap: () => _openAnnouncement(config),
        ),
        const SizedBox(height: 14),
      ],

      // 报修通道关闭提示（仅进行中段）
      if (_segment == 0 && !config.repairFlag) ...[
        FyNotice(
          '报修通道暂未开启：当前为假期或技术员休整时间，系统已暂停接收新工单。感谢您的理解！',
          tone: FyTone.warn,
        ),
        const SizedBox(height: 14),
      ],

      // 工单加载失败
      if (tickets.lastError != null) ...[
        FyNotice(tickets.lastError!, tone: FyTone.danger, onTap: _refreshData),
        const SizedBox(height: 14),
      ],

      // 列表
      if (tickets.isLoading && pool.isEmpty)
        const Column(
          children: [
            FySkeleton(height: 74),
            SizedBox(height: 10),
            FySkeleton(height: 74),
            SizedBox(height: 10),
            FySkeleton(height: 74),
          ],
        )
      else if (pool.isEmpty)
        FyEmpty(
          _segment == 0
              ? (auth.isTechnician ? '当前没有进行中的工单。' : '您当前没有进行中的报修工单。')
              : '暂无历史已结束工单。',
          action: _segment == 0 && !auth.isTechnician && config.repairFlag
              ? FyButton(
                  '我要报修',
                  icon: Icons.build_outlined,
                  onPressed: () => _openRepair(),
                )
              : null,
        )
      else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              FyEyebrow(_segment == 0 ? 'ACTIVE' : 'HISTORY', slash: true),
              const SizedBox(width: 8),
              Text('共 ${pool.length} 单', style: FyType.mono(12, color: c.dim)),
            ],
          ),
        ),
        FyPanel(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            children: [
              for (var i = 0; i < pool.length; i++)
                _TicketCard(
                  ticket: pool[i],
                  current: twoPane && pool[i].id == '${_selectedId ?? ''}',
                  onTap: () => _openDetail(pool[i]),
                ),
            ],
          ),
        ),
      ],

      // 用户主操作（有工单时放在列表后面，避免和空态按钮重复）
      if (_segment == 0 &&
          !auth.isTechnician &&
          config.repairFlag &&
          pool.isNotEmpty) ...[
        const SizedBox(height: 16),
        FyButton(
          '我要报修',
          icon: Icons.build_outlined,
          large: true,
          expand: true,
          onPressed: _openRepair,
        ),
      ],

      // 技术员英雄榜（仅进行中段）
      if (_segment == 0 && auth.isTechnician && config.showTechRank) ...[
        const SizedBox(height: 26),
        _Leaderboard(config: config),
      ],
    ];
  }

  Future<void> _openLogin() async {
    await pushFyPage(context, const LoginPage());
    if (mounted) _refreshData();
  }

  Future<void> _openScan() async {
    final changed = await pushFyPage<bool>(context, ScanGivePage(title: '扫一扫'));
    if (changed == true && mounted) _refreshData();
  }

  Future<void> _openClaimPlaza() async {
    await pushFyPage(context, const ClaimPlazaPage());
    if (mounted) _refreshData();
  }

  Future<void> _openRepair() async {
    await pushFyPage(context, const RepairTermsPage());
    if (mounted) _refreshData();
  }

  Widget _placeholder(String title, String subtitle) {
    final c = FyColors.of(context);
    return FyHatch(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: FyType.disp(16, weight: 700, color: c.ink)),
            const SizedBox(height: 6),
            Text(subtitle, style: FyType.text(13, color: c.dim)),
          ],
        ),
      ),
    );
  }
}

/// 列表卡：状态标签、加急、日期、设备与故障、编号与校区。整卡可点。
class _TicketCard extends StatelessWidget {
  const _TicketCard({
    required this.ticket,
    required this.onTap,
    this.current = false,
  });

  final TicketModel ticket;
  final VoidCallback onTap;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPressRow(
      onTap: onTap,
      current: current,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FyTag(
                ticketStatusLabel(ticket.repairStatus),
                tone: ticketStatusTone(ticket.repairStatus),
              ),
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
            '${ticket.deviceType} · ${ticket.faultType}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          if (ticket.repairDescription.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              ticket.repairDescription,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              FyMono('NO.${ticket.id.padLeft(6, '0')}', size: 11),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${ticket.campus}${ticket.computerBrand.isEmpty ? '' : ' · ${ticket.computerBrand}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.mono(11, color: c.dim),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 技术员英雄榜：校区切换 + 前三名领奖台。
class _Leaderboard extends StatelessWidget {
  const _Leaderboard({required this.config});

  final ConfigProvider config;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final list = config.topTechList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FyEyebrow('LEADERBOARD', slash: true),
            const SizedBox(width: 10),
            Text('技术员英雄榜', style: FyType.disp(15, weight: 700, color: c.ink)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final campus in const ['总榜', '江安', '望江'])
              FyChip(
                campus,
                selected: config.selectedCampusTab == campus,
                onTap: (_) => config.setCampusTab(campus),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (config.isLoadingRank && list.isEmpty)
          const FySkeleton(height: 120)
        else if (list.isEmpty)
          const FyEmpty('本期暂无上榜技术员。')
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < list.length && i < 3; i++)
                Expanded(child: _podiumColumn(context, list[i], i)),
            ],
          ),
      ],
    );
  }

  /// 领奖台：列为第 2 名、第 1 名、第 3 名，冠军列更高、名次编号用黄。
  Widget _podiumColumn(BuildContext context, TopTechModel tech, int index) {
    final c = FyColors.of(context);
    const heights = [110.0, 140.0, 90.0];
    final first = index == 1;
    final rank = index + 1;
    return Column(
      children: [
        FyMono(
          '$rank',
          size: 22,
          weight: 600,
          color: rank == 1 ? c.mark : c.dim,
        ),
        const SizedBox(height: 4),
        Text(
          tech.nickname,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: FyType.text(
            13,
            weight: first ? 600 : 400,
            color: first ? c.ink : c.ink2,
          ),
        ),
        const SizedBox(height: 2),
        FyMono('${tech.count} 台', size: 11, color: c.dim),
        const SizedBox(height: 8),
        Container(
          height: heights[index],
          margin: EdgeInsets.fromLTRB(
            index == 0 ? 6 : 3,
            0,
            index == 2 ? 6 : 3,
            0,
          ),
          decoration: BoxDecoration(
            color: first ? c.panel2 : c.panel,
            border: Border.all(color: first ? c.mark : c.rule),
          ),
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 10),
          child: FyMono('NO.0$rank', size: 11, color: first ? c.mark : c.dim),
        ),
      ],
    );
  }
}
