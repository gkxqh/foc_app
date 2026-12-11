import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/ticket_status.dart';
import '../../fy/fy.dart';
import '../../models/ticket_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/plaza_provider.dart';
import '../../providers/ticket_provider.dart';

/// 接单广场：技术员浏览全部待接单工单，支持校区/品牌/设备/故障筛选、
/// 关键词搜索与日期排序，可直接接单（复用 /v1/ticket/give 的 order_hash 凭据）。
class ClaimPlazaPage extends StatefulWidget {
  const ClaimPlazaPage({super.key});

  @override
  State<ClaimPlazaPage> createState() => _ClaimPlazaPageState();
}

class _ClaimPlazaPageState extends State<ClaimPlazaPage> {
  final _keywordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // 进入页面时主动拉取一次，避免只展示 Provider 中的残留数据；
    // 仅技术员拉取（服务端对其他角色本就 403，无需发无用请求）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (auth.isLoggedIn && auth.isTechnician) {
        context.read<PlazaProvider>().fetchPlaza();
      }
    });
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    final plaza = context.read<PlazaProvider>();
    final auth = context.read<AuthProvider>();
    final ticketProvider = context.read<TicketProvider>();
    // 广场整表刷新（接单会轮换凭据），并联动"进行中"列表与桌面小组件快照
    await plaza.fetchPlaza();
    final user = auth.user;
    if (user != null) {
      await ticketProvider.fetchTickets(role: user.role, uid: user.uid);
    }
  }

  /// 接单：确认弹窗 → give（order_hash）→ 无论成败都整表刷新（服务端已流转）。
  Future<void> _claimTicket(TicketModel ticket) async {
    final confirmed = await showFyConfirm(
      context,
      en: 'CLAIM',
      title: '确认接单？',
      body:
          '接单后「${ticket.deviceType} • ${ticket.faultType}」将进入你的维修中列表，'
          '请尽快联系机主 ${ticket.ownerNickname ?? ''} 处理。',
      confirmText: '确认接单',
    );
    if (!confirmed || !mounted) return;

    final plaza = context.read<PlazaProvider>();
    final auth = context.read<AuthProvider>();
    final ticketProvider = context.read<TicketProvider>();
    final error = await plaza.claimTicket(ticket);
    // 广场整表刷新（接单会轮换凭据），并联动"进行中"列表与桌面小组件快照
    await plaza.fetchPlaza();
    final user = auth.user;
    if (user != null) {
      await ticketProvider.fetchTickets(role: user.role, uid: user.uid);
    }
    if (!mounted) return;
    if (error == null) {
      showFyToast(context, '接单成功，请尽快联系机主', tone: FyTone.ok);
    } else {
      showFyToast(context, error, tone: FyTone.danger);
    }
  }

  /// 清空全部筛选条件时同步清理搜索框文本，避免输入框与状态脱同步
  void _clearAllFilters() {
    _keywordController.clear();
    context.read<PlazaProvider>().clearFilters();
  }

  Future<void> _showPreviewSheet(TicketModel ticket) {
    return showFySheet<void>(
      context,
      en: 'TICKET',
      title: 'No.${ticket.id}',
      children: [
        Builder(
          builder: (sheetContext) {
            final c = FyColors.of(sheetContext);
            final plaza = sheetContext.watch<PlazaProvider>();
            final model = _plainModel(ticket);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ticket.repairImageUrl.isNotEmpty) ...[
                  SizedBox(
                    height: 160,
                    child: CachedNetworkImage(
                      imageUrl: ticket.repairImageUrl,
                      fit: BoxFit.cover,
                      // 七牛签名链接会过期，过期/失败时优雅降级为占位
                      errorWidget: (_, _, _) => Container(
                        color: c.panel2,
                        child: Icon(Icons.broken_image_outlined, color: c.dim),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                FyKV('设备', '${ticket.deviceType} • ${ticket.faultType}'),
                FyKV('品牌型号', [ticket.computerBrand, ?model].join(' ')),
                FyKV('校区', ticket.campus),
                FyKV('保修状态', _warrantyText(ticket.warrantyStatus)),
                if ((ticket.purchaseDate ?? '').isNotEmpty)
                  FyKV('购买日期', ticket.purchaseDate!),
                FyKV('机主', ticket.ownerNickname ?? '未留昵称'),
                FyKV('电话', ticket.phone ?? '未留'),
                FyKV('QQ', _plainQq(ticket) ?? '未留'),
                FyKV('创建时间', ticket.createTime, last: true),
                const SizedBox(height: 12),
                Text('故障描述：', style: FyType.text(13, color: c.dim)),
                const SizedBox(height: 4),
                Text(
                  ticket.repairDescription,
                  style: FyType.text(14, color: c.ink, height: 1.5),
                ),
                const SizedBox(height: 18),
                // 卡片"接单"请求在途时同样禁用，防止并发接单
                FyButton(
                  '接下这一单',
                  expand: true,
                  busy: plaza.isClaiming,
                  onPressed: plaza.isClaiming
                      ? null
                      : () {
                          Navigator.pop(sheetContext);
                          _claimTicket(ticket);
                        },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  void _openFilterSheet() {
    showFySheet<void>(
      context,
      en: 'FILTER',
      title: '高级筛选',
      children: [
        Builder(
          builder: (sheetContext) {
            final plaza = sheetContext.watch<PlazaProvider>();
            final activeCount =
                plaza.brandFilters.length +
                plaza.deviceFilters.length +
                plaza.faultFilters.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Spacer(),
                    if (plaza.hasActiveFilters)
                      FyButton(
                        '清空全部',
                        kind: FyButtonKind.ghost,
                        onPressed: () {
                          _clearAllFilters();
                          // setState 经由 Provider 通知，Builder 会自动重建
                        },
                      ),
                  ],
                ),
                _filterSection(
                  '品牌',
                  ApiConstants.brands,
                  plaza.brandFilters,
                  plaza.toggleBrand,
                ),
                _filterSection(
                  '设备类型',
                  ApiConstants.deviceTypes,
                  plaza.deviceFilters,
                  plaza.toggleDevice,
                ),
                _filterSection(
                  '故障类型',
                  ApiConstants.problemTypes,
                  plaza.faultFilters,
                  plaza.toggleFault,
                ),
                const SizedBox(height: 12),
                FyButton(
                  activeCount > 0 ? '完成（已选 $activeCount 项）' : '完成',
                  expand: true,
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _filterSection(
    String title,
    List<String> options,
    Set<String> selected,
    void Function(String) onToggle,
  ) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: FyType.text(13, weight: 600, color: c.ink2)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                FyChip(
                  option,
                  selected: selected.contains(option),
                  onTap: (_) => onToggle(option),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final plaza = context.watch<PlazaProvider>();
    final activeFilterCount =
        plaza.brandFilters.length +
        plaza.deviceFilters.length +
        plaza.faultFilters.length;

    return FyPage(
      en: 'PLAZA',
      title: '接单广场',
      actions: [
        if (auth.isLoggedIn && auth.isTechnician)
          FyIconButton(
            icon: Icons.tune_rounded,
            label: '高级筛选',
            trailing: activeFilterCount > 0
                ? FyTag('$activeFilterCount', tone: FyTone.accent)
                : null,
            onTap: _openFilterSheet,
          ),
      ],
      body: !auth.isLoggedIn
          ? const Center(child: FyEmpty('请先登录后再使用接单广场'))
          : !auth.isTechnician
          ? const Center(
              child: FyEmpty('仅技术员可访问接单广场', subtitle: '普通用户可在首页发起报修'),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: FySearchField(
                    controller: _keywordController,
                    onChanged: plaza.setKeyword,
                    hint: '搜索型号 / 故障描述 / 品牌',
                  ),
                ),
                _buildFilterRow(plaza),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refreshAll,
                    color: FyColors.of(context).accent,
                    backgroundColor: FyColors.of(context).panel,
                    child: Column(
                      children: [
                        // 有旧数据时刷新失败不再静默：顶部横幅提示可重试
                        if (plaza.lastError != null && plaza.tickets.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: FyNotice(
                              plaza.lastError!,
                              tone: FyTone.warn,
                              onTap: () => plaza.fetchPlaza(),
                            ),
                          ),
                        Expanded(child: _buildListBody(plaza)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterRow(PlazaProvider plaza) {
    final c = FyColors.of(context);
    final campusOptions = ['全部', ...ApiConstants.campuses, '线下'];
    final sortIndex = plaza.sortMode == PlazaSortMode.newestFirst ? 1 : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 640;
          final campusChips = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final campus in campusOptions)
                FyChip(
                  campus,
                  selected: plaza.campusFilter == campus,
                  onTap: (_) => plaza.setCampus(campus),
                ),
            ],
          );
          final sortControl = SizedBox(
            width: 190,
            child: FySegmented(
              options: const ['等待最久', '最新'],
              current: sortIndex,
              onChanged: (i) => plaza.setSortMode(
                i == 1 ? PlazaSortMode.newestFirst : PlazaSortMode.waitLongest,
              ),
            ),
          );
          if (isWide) {
            return Row(
              children: [
                Expanded(child: campusChips),
                const SizedBox(width: 12),
                sortControl,
              ],
            );
          }

          // 窄屏：校区标签一行，数量与排序一行
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              campusChips,
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '待接工单 (${plaza.visibleTickets.length})',
                    style: FyType.text(13, weight: 600, color: c.dim),
                  ),
                  const Spacer(),
                  sortControl,
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildListBody(PlazaProvider plaza) {
    final tickets = plaza.visibleTickets;
    final loadError = plaza.lastError;

    if (plaza.isLoading && plaza.tickets.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          FySkeleton(height: 140),
          SizedBox(height: 10),
          FySkeleton(height: 140),
          SizedBox(height: 10),
          FySkeleton(height: 140),
        ],
      );
    }
    if (plaza.tickets.isEmpty && loadError != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 60),
          FyEmpty(
            loadError,
            action: FyButton(
              '重新加载',
              kind: FyButtonKind.ghost,
              icon: Icons.refresh,
              onPressed: () => plaza.fetchPlaza(),
            ),
          ),
        ],
      );
    }
    if (plaza.tickets.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          SizedBox(height: 60),
          FyEmpty('暂无待接工单', subtitle: '有新的报修单时会出现在这里，可下拉刷新'),
        ],
      );
    }
    if (tickets.isEmpty) {
      // 有数据但被筛选条件过滤光了
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 60),
          FyEmpty(
            '没有符合筛选条件的工单',
            action: FyButton(
              '清空筛选',
              kind: FyButtonKind.ghost,
              icon: Icons.clear_all,
              onPressed: _clearAllFilters,
            ),
          ),
        ],
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount: tickets.length,
          itemBuilder: (ctx, i) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FyCome(
              index: i,
              child: _plazaCard(tickets[i], plaza.isClaiming),
            ),
          ),
        ),
      ),
    );
  }

  Widget _plazaCard(TicketModel ticket, bool claiming) {
    final c = FyColors.of(context);
    final wait = PlazaFilters.formatWaitTime(ticket.createTime);
    final model = _plainModel(ticket);
    return FyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (ticket.isUrgent) ...[
                const FyTag('加急', tone: FyTone.accent),
                const SizedBox(width: 8),
              ],
              if (wait != null)
                Text('已等待 $wait', style: FyType.text(12, color: c.work)),
              const Spacer(),
              FyMono(fyDate(ticket.createTime), size: 11),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => _showPreviewSheet(ticket),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${ticket.deviceType} • ${ticket.faultType}',
                  style: FyType.disp(
                    15,
                    weight: 700,
                    color: c.ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ticket.repairDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(12, color: c.dim, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FyTag(ticket.campus),
              FyTag(ticket.computerBrand),
              if (model != null)
                Text(model, style: FyType.mono(11, color: c.dim)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.person_outline, size: 14, color: c.dim),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  ticket.ownerNickname ?? '机主未留昵称',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(12, color: c.dim),
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.phone_outlined, size: 14, color: c.dim),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  ticket.phone ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.mono(12, color: c.dim),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FyButton(
                '详情',
                kind: FyButtonKind.ghost,
                onPressed: () => _showPreviewSheet(ticket),
              ),
              const Spacer(),
              FyButton(
                '接单',
                icon: Icons.back_hand_outlined,
                busy: claiming,
                onPressed: claiming ? null : () => _claimTicket(ticket),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _plainModel(TicketModel ticket) {
    final m = ticket.model;
    if (m == null || m.isEmpty || m == 'default') return null;
    return m;
  }

  // qq_number 存储格式为 "联系方式类型|号码"，展示时去掉类型前缀（同工单详情页）
  String? _plainQq(TicketModel ticket) {
    final q = ticket.qqNumber;
    if (q == null || q.isEmpty) return null;
    final parts = q.split('|');
    return parts.length > 1 ? parts.sublist(1).join('|') : q;
  }

  String _warrantyText(String? status) {
    switch (status) {
      case 'under':
        return '保修期内';
      case 'expired':
        return '已过保';
      default:
        return '未知';
    }
  }
}
