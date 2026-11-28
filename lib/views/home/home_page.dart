import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/layout/window_class.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/service_texts.dart';
import '../common/empty_state.dart';
import '../common/floating_mascot.dart';
import '../common/responsive_center.dart';
import '../common/skeleton_list.dart';
import '../common/rank_badge.dart';
import '../common/staggered_in.dart';
import '../../models/ticket_model.dart';
import '../../models/tech_stats_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/ticket_provider.dart';
import '../../providers/update_provider.dart';
import '../auth/login_page.dart';
import '../auth/register_page.dart';
import '../common/update_dialog.dart';
import '../overhaul/overhaul_home_page.dart';
import '../overhaul/widgets/overhaul_entry_card.dart';
import 'annual_summary_page.dart';
import 'announcement_page.dart';
import 'claim_plaza_page.dart';
import 'repair_terms_page.dart';
import 'scan_give_page.dart';
import 'tech_id_card_page.dart';
import 'ticket_detail_page.dart';
import 'ticket_detail_view.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _wasLoggedIn = false;
  bool _didInitialRefresh = false;
  // 宽屏双栏右栏当前展示的工单（存 id，展示时从最新列表解析，
  // 刷新后自动跟随新数据，工单消失则回落到占位态）
  String? _selectedTicketId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 首次进入刷新一次；此后仅在登录态从未登录变为已登录时（如登录页返回）
    // 重新拉取，避免 initState 与 didChangeDependencies 双入口在启动时重复请求
    final loggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (!_didInitialRefresh) {
      _didInitialRefresh = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _refreshData();
        _autoCheckUpdate();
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
      await config.fetchTopTech();
    }
    if (auth.isLoggedIn && auth.user != null) {
      await ticket.fetchTickets(role: auth.user!.role, uid: auth.user!.uid);
    }
  }

  // 启动静默检查更新：只有发现「未被忽略」的新版本才弹窗，
  // 无更新/检查失败一律静默，不打扰用户；每次启动仅此一处触发
  Future<void> _autoCheckUpdate() async {
    final update = context.read<UpdateProvider>();
    final result = await update.checkForUpdate(auto: true);
    if (!mounted || result != UpdateCheckResult.newVersion) return;
    if (update.dialogVisible) return;
    showUpdateDialog(context, fromAutoCheck: true);
  }

  void _openRepairTerms() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RepairTermsPage()),
    );
  }

  void _openAnnouncement() {
    final config = context.read<ConfigProvider>();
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

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AnnouncementPage(body: body)),
    );
  }

  Widget _buildAnnouncementBanner(ConfigProvider config) {
    final tipText = config.submitTips.isNotEmpty
        ? config.submitTips
        : (config.globalTips.isNotEmpty ? '四川大学飞扬俱乐部设备报修及志愿维护服务须知' : '');

    if (tipText.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Material(
        color: AppTheme.primaryBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.banner),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.banner),
          onTap: _openAnnouncement,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.campaign_rounded,
                  color: AppTheme.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    tipText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.primaryBlue,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final config = context.watch<ConfigProvider>();
    final ticketProvider = context.watch<TicketProvider>();

    return Scaffold(
      appBar: AppBar(
        // 首页品牌位靠左，与右侧工具区分工（其余页面保持居中标题）
        centerTitle: false,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              // 深浅模式用不同单色 logo：浅色 AppBar 配深色图形，反之白色。
              // 鸟形原始宽高比 1.69，按比例给 36×22 盒避免压扁
              Theme.of(context).brightness == Brightness.dark
                  ? 'assets/preview/fy_logo_dark.png'
                  : 'assets/preview/fy_logo_light.png',
              width: 36,
              height: 22,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: AppSpacing.sm),
            const Text('云上飞扬'),
          ],
        ),
        actions: [
          if (auth.isTechnician) ...[
            IconButton(
              icon: const Icon(Icons.storefront_rounded),
              tooltip: '接单广场',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ClaimPlazaPage()),
                );
                if (mounted) {
                  _refreshData();
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              tooltip: '扫一扫',
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const ScanGivePage(title: '扫一扫')),
                );
                if (changed == true && mounted) {
                  _refreshData();
                }
              },
            ),
            // 低频入口收纳：避免顶栏右侧图标拥挤（技术员证在个人中心也有入口）
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              tooltip: '更多',
              onSelected: (value) {
                if (value == 'tech_id') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TechIdCardPage()),
                  );
                } else if (value == 'annual') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AnnualSummaryPage(),
                    ),
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'tech_id',
                  child: Row(
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 20,
                        color: AppTheme.rankGold,
                      ),
                      SizedBox(width: 12),
                      Text('技术员证'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'annual',
                  child: Row(
                    children: [
                      Icon(
                        Icons.insights_rounded,
                        size: 20,
                        color: AppTheme.primaryBlue,
                      ),
                      SizedBox(width: 12),
                      Text('年度总结'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: !auth.isLoggedIn
            ? _buildNotLoggedInView()
            : useTwoPane(context)
            ? _buildTwoPane(config, ticketProvider, isTech: auth.isTechnician)
            : auth.isTechnician
            ? _buildTechnicianView(config, ticketProvider)
            : _buildUserView(config, ticketProvider),
      ),
      floatingActionButton:
          (auth.isLoggedIn && !auth.isTechnician && config.repairFlag)
          ? FloatingActionButton.extended(
              onPressed: _openRepairTerms,
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.build_rounded),
              label: const Text('我要报修'),
            )
          : null,
    );
  }

  Widget _buildNotLoggedInView() {
    return ResponsiveCenter(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        children: [
          const SizedBox(height: AppSpacing.xxxl),
          // 吉祥物迎宾：首次打开的第一眼即建立"社团服务"的亲近感
          // （与已登录空态同一套 PopIn 入场 + 浮动待机动效）
          const Center(
            child: FloatingMascot(
              asset: 'assets/illustrations/fy_q.png',
              fallbackIcon: Icons.cloud_outlined,
              height: 150,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const Center(child: Text('欢迎使用云上飞扬', style: AppText.titleXl)),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: Text(
              '四川大学飞扬俱乐部设备报修及维护服务',
              style: AppText.caption.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxxl),
          // 大修活动入口：未登录也可用机主查询，卡片智能显隐
          OverhaulEntryCard(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OverhaulHomePage()),
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
              );
            },
            icon: const Icon(Icons.login_rounded),
            label: const Text('登录'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          // 注册入口：App 内直接手机号注册（2026-09-14 起不再跳转小程序）
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '还没有账号？',
                style: AppText.captionSm.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RegisterPage()),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('手机号注册'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 工单加载失败横幅（网络异常时保留旧数据并提示，与"无工单"区分）
  Widget _buildTicketErrorBanner(TicketProvider ticketProvider) {
    final error = ticketProvider.lastError;
    if (error == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Material(
        color: AppTheme.warningOrange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.banner),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.banner),
          onTap: () {
            // 请求进行中不再重复触发，防止连点与下拉刷新并发叠加
            if (ticketProvider.isLoading) return;
            final auth = context.read<AuthProvider>();
            if (auth.isLoggedIn && auth.user != null) {
              ticketProvider.fetchTickets(
                role: auth.user!.role,
                uid: auth.user!.uid,
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  color: AppTheme.warningOrange,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    error,
                    style: AppText.caption.copyWith(
                      color: AppTheme.warningOrange,
                    ),
                  ),
                ),
                Text(
                  '点击重试',
                  style: AppText.captionSm.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 宽屏（≥720dp）列表-详情双栏：左栏仍是原列表流（点卡就地选中而非
  /// 整页 push），右栏展示选中工单详情；未选中时显示占位引导
  Widget _buildTwoPane(
    ConfigProvider config,
    TicketProvider ticketProvider, {
    required bool isTech,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // 展开态越宽左栏略放宽，给右栏详情留出可读宽度
    final leftWidth = screenWidth >= 840 ? 360.0 : 300.0;
    final selected = _selectedTicketOf(ticketProvider);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: leftWidth,
          child: isTech
              ? _buildTechnicianView(
                  config,
                  ticketProvider,
                  selectOnly: true,
                  selectedId: _selectedTicketId,
                )
              : _buildUserView(
                  config,
                  ticketProvider,
                  selectOnly: true,
                  selectedId: _selectedTicketId,
                ),
        ),
        const VerticalDivider(width: 1, thickness: 1),
        Expanded(
          child: selected == null
              ? const Center(
                  child: EmptyState(
                    icon: Icons.assignment_outlined,
                    title: '选择工单查看详情',
                    subtitle: '在左侧选择一个进行中的工单',
                    minHeight: 200,
                  ),
                )
              : ResponsiveCenter(
                  child: TicketDetailView(
                    // 状态/凭证变化时重建内容体，保证与最新数据一致
                    key: ValueKey(
                      Object.hash(
                        selected.id,
                        selected.repairStatus,
                        selected.completeImageUrl,
                      ),
                    ),
                    ticket: selected,
                    onFinished: () {
                      // 直接结束/取消后工单已离开进行中列表：刷新并取消选中
                      _refreshData();
                      setState(() => _selectedTicketId = null);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  TicketModel? _selectedTicketOf(TicketProvider tp) {
    final id = _selectedTicketId;
    if (id == null) return null;
    for (final t in tp.activeTickets) {
      if (t.id == id) return t;
    }
    return null;
  }

  Widget _buildUserView(
    ConfigProvider config,
    TicketProvider ticketProvider, {
    bool selectOnly = false,
    String? selectedId,
  }) {
    final activeList = ticketProvider.activeTickets;

    if (ticketProvider.isLoading && activeList.isEmpty) {
      return const SkeletonList();
    }

    return ResponsiveCenter(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (config.showAnnouncement) _buildAnnouncementBanner(config),
          _buildTicketErrorBanner(ticketProvider),
          // 飞扬大修活动入口（活动空窗期对持凭据用户自动隐藏）
          OverhaulEntryCard(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OverhaulHomePage()),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (!config.repairFlag) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: AppTheme.warningOrange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(
                  color: AppTheme.warningOrange.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.bedtime_outlined,
                    size: 48,
                    color: AppTheme.warningOrange,
                  ),
                  SizedBox(height: AppSpacing.md),
                  Text(
                    '报修通道暂未开启',
                    style: AppText.title.copyWith(
                      color: AppTheme.warningOrange,
                    ),
                  ),
                  SizedBox(height: AppSpacing.sm),
                  Text(
                    '当前为假期或技术员休整时间，系统已暂停接收新工单。感谢您的理解！',
                    textAlign: TextAlign.center,
                    style: AppText.caption.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (activeList.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('我的进行中工单', style: AppText.title),
                Text(
                  '共 ${activeList.length} 单',
                  style: AppText.captionSm.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...activeList.indexed.map(
              (e) => _buildTicketCard(
                e.$2,
                index: e.$1,
                selectOnly: selectOnly,
                selected: e.$2.id == selectedId,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ] else if (config.repairFlag) ...[
            const EmptyState(
              icon: Icons.assignment_turned_in_outlined,
              image: 'assets/illustrations/fy_q.png',
              title: '您当前没有进行中的报修工单',
              subtitle: '如遇电脑软硬件故障，请点击右下方按钮发起报修',
              minHeight: 220,
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ],
      ),
    );
  }

  Widget _buildTechnicianView(
    ConfigProvider config,
    TicketProvider ticketProvider, {
    bool selectOnly = false,
    String? selectedId,
  }) {
    final activeList = ticketProvider.activeTickets;

    if (ticketProvider.isLoading && activeList.isEmpty) {
      return const SkeletonList();
    }

    return ResponsiveCenter(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (config.showAnnouncement) _buildAnnouncementBanner(config),
          _buildTicketErrorBanner(ticketProvider),
          // 飞扬大修活动入口（活动空窗期对持凭据用户自动隐藏）
          OverhaulEntryCard(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OverhaulHomePage()),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (activeList.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('我的进行中工单', style: AppText.title),
                Text(
                  '共 ${activeList.length} 单',
                  style: AppText.captionSm.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...activeList.indexed.map(
              (e) => _buildTicketCard(
                e.$2,
                index: e.$1,
                selectOnly: selectOnly,
                selected: e.$2.id == selectedId,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          // 技术员排行榜（受软件设置开关控制）
          if (config.showTechRank) ...[
            // 标题与榜单切换 chips 允许换行：窄宽度（横屏/分屏）下不溢出
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: 8,
              children: [
                const Text('技术员英雄榜', style: AppText.title),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: ['总榜', '江安', '望江'].map((tab) {
                      final isSelected = config.selectedCampusTab == tab;
                      return Padding(
                        padding: const EdgeInsets.only(left: 6.0),
                        child: ChoiceChip(
                          label: Text(
                            tab,
                            maxLines: 1,
                            softWrap: false,
                          ),
                          selected: isSelected,
                          // M3 默认选中带勾选标记（宽 20px+），切换时新旧标记动画
                          // 不同步会让行宽中途回落：临界宽度下标题行在 1/2 排间
                          // 反复翻转（榜单跳动闪烁），选中态由底色高亮已足够区分
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => config.setCampusTab(tab),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildPodiumView(config),
          ] else if (activeList.isEmpty) ...[
            const EmptyState(
              icon: Icons.done_all_rounded,
              image: 'assets/illustrations/fy_q.png',
              title: '当前没有进行中的工单',
              minHeight: 220,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPodiumView(ConfigProvider config) {
    final list = config.topTechList;

    // 仅首次加载（没有任何可展示的旧数据）才用骨架屏；切榜刷新时
    // 旧榜单原地淡显、新数据到达后无缝替换，避免每次切换都闪一遍骨架
    if (config.isLoadingRank && list.isEmpty) {
      return const SkeletonList(
        variant: SkeletonVariant.podium,
        itemCount: 1,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
      );
    }

    if (list.isEmpty) {
      return const EmptyState(
        icon: Icons.emoji_events_outlined,
        title: '本期暂无上榜技术员',
        minHeight: 160,
      );
    }

    // 刷新中旧榜单淡显提示"数据更新中"，请求返回后自动恢复
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: config.isLoadingRank ? 0.45 : 1.0,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.xl,
            horizontal: AppSpacing.md,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Flexible 让长昵称的省略号真正生效，也避免 3 列在宽卡上互挤溢出
              if (list.length > 1)
                Flexible(child: _buildPodiumColumn(context, list[1], 2, 110)),
              if (list.isNotEmpty)
                Flexible(child: _buildPodiumColumn(context, list[0], 1, 140)),
              if (list.length > 2)
                Flexible(child: _buildPodiumColumn(context, list[2], 3, 90)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPodiumColumn(
    BuildContext context,
    TopTechModel item,
    int rank,
    double height,
  ) {
    final Color color = switch (rank) {
      1 => AppTheme.rankGold,
      2 => AppTheme.rankSilver,
      _ => AppTheme.rankBronze,
    };
    return Column(
      children: [
        RankBadge(rank: rank, size: 30),
        const SizedBox(height: 6),
        Text(
          item.nickname,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.caption.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${item.count} 台',
          style: AppText.captionSm.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: 70,
          height: height - 60,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.thumb),
            ),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          alignment: Alignment.center,
          child: Text(
            'No.$rank',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTicketCard(
    TicketModel ticket, {
    required int index,
    bool selectOnly = false,
    bool selected = false,
  }) {
    return StaggeredIn(
      index: index,
      child: Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        // 双栏模式下选中卡高亮描边，标示右栏当前内容
        color: selected ? AppTheme.primaryBlue.withValues(alpha: 0.06) : null,
        shape: selected
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                side: BorderSide(
                  color: AppTheme.primaryBlue.withValues(alpha: 0.5),
                ),
              )
            : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () async {
            // 宽屏双栏：点卡就地选中，不再整页 push
            if (selectOnly) {
              setState(() => _selectedTicketId = ticket.id);
              return;
            }
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TicketDetailPage(ticket: ticket),
              ),
            );
            if (mounted) {
              _refreshData();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Hero(
                      tag: 'ticket-status-${ticket.id}',
                      child: Material(
                        type: MaterialType.transparency,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.getStatusColor(ticket.repairStatus)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(
                              AppRadius.badge,
                            ),
                          ),
                          child: Text(
                            AppTheme.getStatusText(ticket.repairStatus),
                            style: AppText.captionSm.copyWith(
                              color: AppTheme.getStatusColor(
                                ticket.repairStatus,
                              ),
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      ticket.createTime,
                      style: AppText.captionSm.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${ticket.deviceType} • ${ticket.faultType}',
                  style: AppText.title,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  ticket.repairDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                // 品牌名可能较长（如「机械革命/Thunderobot」），窄宽度换行防溢出
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Chip(
                      label: Text(ticket.campus, style: AppText.micro),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                    Chip(
                      label: Text(ticket.computerBrand, style: AppText.micro),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
