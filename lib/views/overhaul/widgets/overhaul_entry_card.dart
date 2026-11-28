import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../main_scaffold.dart';
import '../../../providers/overhaul_provider.dart';

/// 大修活动入口卡片（首页 / 活动页共用）。
/// 智能显隐：持大修凭据且确认当前无活动 → 隐藏；
/// 其余情况（无凭据的普通机主 / 探测失败 / 活动进行中）→ 显示。
/// Provider 缺失时（如部分冒烟测试环境）优雅降级为常显卡片。
class OverhaulEntryCard extends StatelessWidget {
  const OverhaulEntryCard({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    OverhaulProvider? overhaul;
    try {
      overhaul = Provider.of<OverhaulProvider>(context);
    } on ProviderNotFoundException {
      overhaul = null;
    }
    // 智能显隐：已探测确认无活动时收起入口，避免活动空窗期打扰
    if (overhaul?.hasCurrentActivity == false) {
      return const SizedBox.shrink();
    }

    final activityName = overhaul?.currentActivityName;
    final subtitle = (activityName != null && activityName.isNotEmpty)
        ? '进行中 · $activityName'
        : '线下集中维修活动 · 支持机主查询订单';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Card(
        elevation: 1.5,
        shadowColor: const Color(0x141966d2),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () {
            // 优先跳转底栏「大修」Tab(与大修主页一致,含身份自动进入);
            // 用户在底栏设置隐藏了大修 Tab 时,才打开独立的大修页面
            if (!MainScaffold.trySwitchToTab('overhaul')) {
              onTap?.call();
            }
          },
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryBlue.withValues(alpha: 0.10),
                  AppTheme.primaryBlue.withValues(alpha: 0.03),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Icon(
                    Icons.build_circle_rounded,
                    color: AppTheme.primaryBlue,
                    size: 26,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('飞扬大修', style: AppText.titleLg),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppText.caption.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.primaryBlue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
