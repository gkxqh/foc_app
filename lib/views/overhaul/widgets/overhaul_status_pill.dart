import 'package:flutter/material.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';

/// 大修工单状态胶囊（对齐网页端 status-pill 的信息密度，配色沿用 App 状态色板）
class OverhaulStatusPill extends StatelessWidget {
  const OverhaulStatusPill({super.key, required this.status, this.small = false});

  final String status;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 1.5 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Text(
        OverhaulConstants.statusLabel(status),
        style: TextStyle(
          fontSize: small ? 10.5 : 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  static Color _statusColor(String status) {
    switch (status) {
      case OverhaulConstants.statusWaitingAssignment:
        return AppTheme.infoBlue;
      case OverhaulConstants.statusAssigned:
        return AppTheme.primaryDark;
      case OverhaulConstants.statusRepairing:
        return AppTheme.warningOrange;
      case OverhaulConstants.statusReadyForPickup:
        return const Color(0xFFB8860B);
      case OverhaulConstants.statusNotified:
        return const Color(0xFF8E6BB1);
      case OverhaulConstants.statusCompleted:
        return AppTheme.accentColor;
      case OverhaulConstants.statusCancelled:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }
}

/// 留证节点计数角标（「开工前留证 2 · 完成留证 1」样式的紧凑计数）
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: (count > 0 ? AppTheme.accentColor : Colors.grey)
            .withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Text(
        '${OverhaulConstants.evidenceNodeLabel(node)} $count',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: count > 0 ? AppTheme.accentColor : Colors.grey,
        ),
      ),
    );
  }
}
