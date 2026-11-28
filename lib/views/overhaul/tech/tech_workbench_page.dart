import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../providers/overhaul_provider.dart';
import '../../common/empty_state.dart';
import '../../common/staggered_in.dart';
import '../widgets/overhaul_status_pill.dart';
import 'tech_order_detail_page.dart';
import 'tech_scan_claim_page.dart';

/// 技术员工作台：当前维修单 / 待接单池 / 历史记录。
/// 页面驻留期间 6 秒轮询刷新（App 退后台自动暂停），新单红色横幅闪烁提醒。
class TechWorkbenchPage extends StatefulWidget {
  const TechWorkbenchPage({super.key});

  @override
  State<TechWorkbenchPage> createState() => _TechWorkbenchPageState();
}

class _TechWorkbenchPageState extends State<TechWorkbenchPage> {
  bool _historyExpanded = false;

  @override
  void initState() {
    super.initState();
    final overhaul = context.read<OverhaulProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      overhaul.loadTechOrders(force: true);
      overhaul.startTechPolling();
    });
  }

  @override
  void dispose() {
    context.read<OverhaulProvider>().stopTechPolling();
    super.dispose();
  }

  Future<void> _refresh() async {
    await context.read<OverhaulProvider>().loadTechOrders(force: true);
  }

  void _openOrder(OverhaulOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TechOrderDetailPage(order: order),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final active = overhaul.techActiveOrders;
    final pool = overhaul.techPool;
    final history = overhaul.techHistoryOrders;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          overhaul.technician?.displayName.isNotEmpty == true
              ? '${overhaul.technician!.displayName} 的维修单'
              : '我的维修单',
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.qr_code_scanner_rounded),
            tooltip: '扫二维码领取工单',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TechScanClaimPage()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.swap_horiz_rounded),
            tooltip: '切换身份',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            // 新工单闪烁提醒
            AnimatedOpacity(
              opacity: overhaul.hasNewTechOrder ? 1 : 0.55,
              duration: const Duration(milliseconds: 400),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: overhaul.hasNewTechOrder
                      ? AppTheme.errorRed.withValues(alpha: 0.12)
                      : Theme.of(context).colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: overhaul.hasNewTechOrder
                          ? AppTheme.errorRed
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '发现明显外观问题请先拍照留证再开始维修！',
                        style: AppText.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: overhaul.hasNewTechOrder
                              ? AppTheme.errorRed
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 当前维修单
            _SectionHeader(title: '当前维修单', count: active.length),
            if (active.isEmpty)
              const EmptyState(
                icon: Icons.construction_rounded,
                title: '暂无当前维修单',
              )
            else
              ...active.asMap().entries.map(
                    (entry) => StaggeredIn(
                      index: entry.key,
                      child: _ActiveOrderCard(
                        order: entry.value,
                        onTap: () => _openOrder(entry.value),
                      ),
                    ),
                  ),
            // 待接单池
            _SectionHeader(title: '待接单（本活动全部）', count: pool.length),
            if (pool.isEmpty)
              const EmptyState(
                icon: Icons.inbox_rounded,
                title: '本活动暂无待接单',
              )
            else
              ...pool.map(
                (order) => _PoolOrderCard(order: order),
              ),
            const SizedBox(height: AppSpacing.sm),
            // 历史记录折叠区
            Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.card),
                onTap: () =>
                    setState(() => _historyExpanded = !_historyExpanded),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 20),
                      const SizedBox(width: AppSpacing.sm),
                      Text('历史记录', style: AppText.titleSm),
                      const SizedBox(width: AppSpacing.sm),
                      Text('${history.length} 单', style: AppText.caption),
                      const Spacer(),
                      Icon(
                        _historyExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_historyExpanded)
              ...history.map((order) => _HistoryOrderCard(order: order)),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        0,
        AppSpacing.lg,
        0,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Text(title, style: AppText.title),
          const Spacer(),
          Text('$count 单', style: AppText.caption.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          )),
        ],
      ),
    );
  }
}

/// 进行中维修单卡片（点击进详情开始维修）
class _ActiveOrderCard extends StatelessWidget {
  const _ActiveOrderCard({required this.order, required this.onTap});

  final OverhaulOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(order.orderNo, style: AppText.title),
                    const SizedBox(width: AppSpacing.sm),
                    OverhaulStatusPill(status: order.status, small: true),
                    const Spacer(),
                    Text(
                      order.status == 'assigned' ? '查看并开始' : '继续维修',
                      style: AppText.caption.copyWith(
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${order.activityLine} · ${order.stationNo}号位',
                  style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(order.deviceLine, style: AppText.body),
                Text(order.ownerLine, style: AppText.body),
                if (order.problemDescription.isNotEmpty)
                  Text(
                    order.problemDescription,
                    style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    EvidenceCountChip(
                      node: 'pre_repair',
                      count: order.evidenceCount('pre_repair'),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    EvidenceCountChip(
                      node: 'post_repair',
                      count: order.evidenceCount('post_repair'),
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

/// 待接单池卡片（只读：由 6 号位派单后进入我的维修单）
class _PoolOrderCard extends StatelessWidget {
  const _PoolOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.35),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(order.orderNo, style: AppText.titleSm),
                  const SizedBox(width: AppSpacing.sm),
                  OverhaulStatusPill(status: order.status, small: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${order.stationNo}号位 · ${order.deviceLine}',
                style: AppText.body,
              ),
              Text(
                order.ownerLine,
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              if (order.problemDescription.isNotEmpty)
                Text(
                  order.problemDescription,
                  style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '由 6 号位派单后进入你的维修单',
                style: AppText.micro.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 历史记录卡片（只读紧凑展示）
class _HistoryOrderCard extends StatelessWidget {
  const _HistoryOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(order.orderNo, style: AppText.titleSm),
                  const SizedBox(width: AppSpacing.sm),
                  OverhaulStatusPill(status: order.status, small: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${OverhaulConstants.statusLabel(order.status)} · ${order.activityName}',
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              Text(order.deviceLine, style: AppText.body),
              Text(order.ownerLine, style: AppText.caption),
              if (order.problemDescription.isNotEmpty)
                Text(
                  order.problemDescription,
                  style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
