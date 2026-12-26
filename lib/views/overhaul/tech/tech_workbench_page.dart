import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../providers/overhaul_provider.dart';
import '../widgets/overhaul_fy_kit.dart';
import '../widgets/overhaul_status_pill.dart';
import 'tech_order_detail_page.dart';
import 'tech_scan_claim_page.dart';

/// 技术员工作台：当前维修单 / 待接单池 / 历史记录。
/// 页面驻留期间 6 秒轮询刷新（App 退后台自动暂停），新单提示条提醒。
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

  Future<void> _openOrder(OverhaulOrder order) async {
    final changed = await pushFyPage<bool>(
      context,
      TechOrderDetailPage(order: order),
    );
    if (changed == true && mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final active = overhaul.techActiveOrders;
    final pool = overhaul.techPool;
    final history = overhaul.techHistoryOrders;

    return FyPage(
      en: 'TECH',
      title: overhaul.technician?.displayName.isNotEmpty == true
          ? '${overhaul.technician!.displayName} 的维修单'
          : '我的维修单',
      actions: [
        FyIconButton(
          icon: Icons.qr_code_scanner,
          label: '扫二维码领取工单',
          onTap: () async {
            await pushFyPage(context, const TechScanClaimPage());
          },
        ),
        FyIconButton(
          icon: Icons.swap_horiz,
          label: '切换身份',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      body: FyBody(
        maxWidth: 860,
        onRefresh: _refresh,
        children: [
          // 新工单提示（provider 置位 hasNewTechOrder 时转醒目色）
          AnimatedOpacity(
            opacity: overhaul.hasNewTechOrder ? 1 : 0.6,
            duration: Fy.d(context, Fy.row),
            child: FyNotice(
              '发现明显外观问题请先拍照留证再开始维修！',
              tone: overhaul.hasNewTechOrder ? FyTone.danger : FyTone.warn,
            ),
          ),
          // 当前维修单
          FySection(
            en: 'ACTIVE',
            cn: '当前维修单',
            first: true,
            trailing: FyMono('${active.length} 单', size: 11),
            children: [
              if (active.isEmpty)
                const FyEmpty('暂无当前维修单', subtitle: '由 6 号位派单后出现在这里')
              else
                ...active.map(
                  (order) => FyOverhaulOrderCard(
                    order: order,
                    onTap: () => _openOrder(order),
                    trailing: [
                      EvidenceCountChip(
                        node: 'pre_repair',
                        count: order.evidenceCount('pre_repair'),
                      ),
                      const SizedBox(width: 6),
                      EvidenceCountChip(
                        node: 'post_repair',
                        count: order.evidenceCount('post_repair'),
                      ),
                      const Spacer(),
                      FyTag(
                        order.status == 'assigned' ? '查看并开始' : '继续维修',
                        tone: FyTone.accent,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          // 待接单池（只读：由 6 号位派单后进入我的维修单）
          FySection(
            en: 'POOL',
            cn: '待接单（本活动全部）',
            trailing: FyMono('${pool.length} 单', size: 11),
            children: [
              if (pool.isEmpty)
                const FyEmpty('本活动暂无待接单')
              else
                ...pool.map((order) => _PoolOrderCard(order: order)),
            ],
          ),
          // 历史记录折叠区
          FyDivider(
            label: 'HISTORY / 历史记录 ${history.length} 单',
            expanded: _historyExpanded,
            onTap: () =>
                setState(() => _historyExpanded = !_historyExpanded),
          ),
          if (_historyExpanded)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  for (final order in history) _HistoryOrderCard(order: order),
                ],
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// 待接单池卡片（只读，不带按压反馈）。
class _PoolOrderCard extends StatelessWidget {
  const _PoolOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPressRow(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OverhaulStatusPill(status: order.status, small: true),
              const Spacer(),
              FyMono('NO.${order.orderNo}', size: 11),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${order.deviceLine} · ${order.stationNo}号位',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          const SizedBox(height: 2),
          Text(
            order.ownerLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.mono(11, color: c.dim),
          ),
          if (order.problemDescription.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              order.problemDescription,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            '由 6 号位派单后进入你的维修单',
            style: FyType.mono(10, color: c.dim),
          ),
        ],
      ),
    );
  }
}

/// 历史记录卡片（只读紧凑展示）。
class _HistoryOrderCard extends StatelessWidget {
  const _HistoryOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPressRow(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OverhaulStatusPill(status: order.status, small: true),
              const Spacer(),
              FyMono('NO.${order.orderNo}', size: 11),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            order.deviceLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          const SizedBox(height: 2),
          Text(
            '${OverhaulConstants.statusLabel(order.status)} · ${order.activityName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(12, color: c.dim, height: 1.4),
          ),
          Text(
            order.ownerLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.mono(11, color: c.dim),
          ),
          if (order.problemDescription.isNotEmpty)
            Text(
              order.problemDescription,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
        ],
      ),
    );
  }
}
