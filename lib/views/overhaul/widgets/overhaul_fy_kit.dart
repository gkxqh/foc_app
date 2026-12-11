import 'package:flutter/material.dart';

import '../../../core/constants/ticket_status.dart' show fyDate;
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_order.dart';
import 'overhaul_status_pill.dart';

/// fy 化的大修工单卡：dispatch / service / tech / admin 四处列表共用。
///
/// 结构：状态标签 + NO.单号 → 设备一行 → 故障描述（两行省略）→
/// 机主/学院/日期一行 → 可选的操作按钮排（[trailing]）。
/// 整卡可点（FyPressRow），[current] 时左缘落强调色条。
class FyOverhaulOrderCard extends StatelessWidget {
  const FyOverhaulOrderCard({
    super.key,
    required this.order,
    required this.onTap,
    this.current = false,
    this.trailing,
  });

  final OverhaulOrder order;
  final VoidCallback onTap;

  /// 双栏布局中当前选中的卡：左缘强调色条
  final bool current;

  /// 卡底部的操作按钮排（登记修完 / 通知 / 取机等）
  final List<Widget>? trailing;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final problem = order.problemDescription;
    final owner =
        '${order.customerName}${order.college.isEmpty ? '' : ' · ${order.college}'}';
    return FyPressRow(
      onTap: onTap,
      current: current,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OverhaulStatusPill(status: order.status),
              if (order.technicianName.isNotEmpty) ...[
                const SizedBox(width: 8),
                FyTag(order.technicianName, tone: FyTone.neutral),
              ],
              const Spacer(),
              FyMono('NO.${order.orderNo}', size: 11),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            order.deviceModel.isEmpty
                ? order.deviceType
                : '${order.deviceType} · ${order.deviceModel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          if (problem.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              problem,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              FyMono(fyDate(order.createdAt), size: 11),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  owner,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.mono(11, color: c.dim),
                ),
              ),
              // 工位编号是结构标注：黄
              FyMono('${order.stationNo} 号位', size: 10, color: c.mark),
            ],
          ),
          if (trailing != null && trailing!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: trailing!),
          ],
        ],
      ),
    );
  }
}

/// 大修状态 → 语义色调（供列表页/详情页直接取色画标记）。
FyTone overhaulStatusTone(String status) =>
    OverhaulStatusPill.overhaulStatusTone(status);

/// 「活动锁定」提示：开单入口被关时的统一文案块。
class OverhaulLockedNotice extends StatelessWidget {
  const OverhaulLockedNotice({super.key, this.reason = ''});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return FyNotice(
      reason.isEmpty
          ? '当前活动已锁定录入：系统暂停接收新工单，工单查询与维修流程不受影响。'
          : '当前活动已锁定录入：$reason',
      tone: FyTone.warn,
    );
  }
}
