import 'package:flutter/material.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';

/// 大修工单状态标签：fy 风格（FyTag + 状态语义色调）。
/// 与网页端 statusLabel 同文案；色调约定：
/// 待接机=info、已分配=work、维修中=accent（当前位置）、
/// 待通知=warn（要看一眼）、待取机=info、已完成=ok、已取消=neutral。
class OverhaulStatusPill extends StatelessWidget {
  const OverhaulStatusPill({super.key, required this.status, this.small = false});

  final String status;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final tone = overhaulStatusTone(status);
    if (small) {
      // 小号：细线框标签（FyTag 本体不带 small 档，这里紧凑重排）
      final c = FyColors.of(context);
      final toneColor = tone == FyTone.accent
          ? c.accent
          : tone == FyTone.neutral
          ? c.gray
          : tone == FyTone.ok
          ? c.ok
          : tone == FyTone.info
          ? c.info
          : tone == FyTone.work
          ? c.work
          : tone == FyTone.warn
          ? c.warn
          : tone == FyTone.danger
          ? c.danger
          : c.gray;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: tone == FyTone.accent ? c.accent : Colors.transparent,
          border: tone == FyTone.accent
              ? null
              : Border.all(color: toneColor),
        ),
        child: Text(
          OverhaulConstants.statusLabel(status),
          style: FyType.tag(
            tone == FyTone.accent ? c.onAccent : toneColor,
          ),
        ),
      );
    }
    return FyTag(OverhaulConstants.statusLabel(status), tone: tone);
  }

  /// 状态 → 语义色调。
  static FyTone overhaulStatusTone(String status) => switch (status) {
    OverhaulConstants.statusWaitingAssignment => FyTone.info,
    OverhaulConstants.statusAssigned => FyTone.work,
    OverhaulConstants.statusRepairing => FyTone.accent,
    OverhaulConstants.statusReadyForPickup => FyTone.warn,
    OverhaulConstants.statusNotified => FyTone.info,
    OverhaulConstants.statusCompleted => FyTone.ok,
    OverhaulConstants.statusCancelled => FyTone.neutral,
    _ => FyTone.neutral,
  };
}

/// 留证节点计数角标（「开工前留证 2」样式的紧凑计数）。
/// 有留证=强调黄填充，无留证=中性灰线框。
class EvidenceCountChip extends StatelessWidget {
  const EvidenceCountChip({
    super.key,
    required this.node,
    required this.count,
  });

  final String node;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final has = count > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: has ? c.accent : Colors.transparent,
        border: has ? null : Border.all(color: c.gray),
      ),
      child: Text(
        '${OverhaulConstants.evidenceNodeLabel(node)} $count',
        style: FyType.tag(has ? c.onAccent : c.gray),
      ),
    );
  }
}
