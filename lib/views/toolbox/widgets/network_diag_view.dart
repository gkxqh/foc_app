import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/toolbox_item_model.dart';
import '../../../services/network_diag_service.dart';

class NetworkDiagView extends StatefulWidget {
  const NetworkDiagView({super.key});

  @override
  State<NetworkDiagView> createState() => _NetworkDiagViewState();
}

class _NetworkDiagViewState extends State<NetworkDiagView> {
  final NetworkDiagService _service = NetworkDiagService();
  bool _isTesting = false;
  final List<NetworkProbeResult> _results = [];
  NetworkHealthSummary _summary = const NetworkHealthSummary(
    status: HealthStatus.unknown,
    title: '尚未进行本机网络检查',
    description: '点击下方按钮，诊断校内门户、国内主干与海外知名网站网络状况。',
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startDiagnostic();
    });
  }

  Future<void> _startDiagnostic() async {
    if (_isTesting) return;

    setState(() {
      _isTesting = true;
      _results.clear();
      _summary = const NetworkHealthSummary(
        status: HealthStatus.unknown,
        title: '正在检测网络节点...',
        description: '正在检测校内认证门户 (192.168.2.135)、国内 DNS 及国际网站...',
      );
    });

    try {
      await for (final res in _service.probeAllStream()) {
        if (!mounted) return;
        setState(() {
          _results.add(res);
          _summary = _service.evaluate(_results);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isTesting = false;
          _summary = _service.evaluate(_results);
        });
      }
    }
  }

  Color _getStatusColor(HealthStatus status) {
    switch (status) {
      case HealthStatus.excellent:
        return AppTheme.accentColor;
      case HealthStatus.good:
        return AppTheme.primaryBlue;
      case HealthStatus.highLatency:
        return AppTheme.warningOrange;
      case HealthStatus.needAuth:
        return const Color(0xFFE91E63);
      case HealthStatus.offline:
        return AppTheme.errorRed;
      case HealthStatus.unknown:
        return AppTheme.rankSilver;
    }
  }

  IconData _getStatusIcon(HealthStatus status) {
    switch (status) {
      case HealthStatus.excellent:
        return Icons.verified_rounded;
      case HealthStatus.good:
        return Icons.check_circle_rounded;
      case HealthStatus.highLatency:
        return Icons.speed_rounded;
      case HealthStatus.needAuth:
        return Icons.vpn_lock_rounded;
      case HealthStatus.offline:
        return Icons.cloud_off_rounded;
      case HealthStatus.unknown:
        return Icons.network_check_rounded;
    }
  }

  Color _getLatencyColor(int latencyMs, bool isSuccess) {
    if (!isSuccess || latencyMs < 0) return AppTheme.errorRed;
    if (latencyMs < 60) return AppTheme.accentColor;
    if (latencyMs < 130) return AppTheme.primaryBlue;
    if (latencyMs < 250) return AppTheme.warningOrange;
    return AppTheme.errorRed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = _getStatusColor(_summary.status);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // 顶部综合健康状态卡
        Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: statusColor.withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getStatusIcon(_summary.status),
                        color: statusColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _summary.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _summary.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: statusColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    onPressed: _isTesting ? null : _startDiagnostic,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      _isTesting ? '正在深度检查中...' : '重新检查网络',
                      style: AppText.body.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.lg),

        // 1. 国内与校内网络标题
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '国内与校内网络节点',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
              if (_isTesting)
                Text(
                  '探测中 ${_results.length}/${NetworkDiagService.defaultTargets.length}...',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.primaryBlue,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),

        // 国内与校内网络卡片列表
        _buildTargetCard(
          context,
          targets: NetworkDiagService.defaultDomesticTargets,
        ),

        // 两者上下分开一段距离 (24dp)
        const SizedBox(height: AppSpacing.xxl),

        // 2. 国际网络检查标题 (带说明：不通过不影响网络状态判断)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.public_rounded,
                    size: 18,
                    color: colorScheme.secondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '国际网络检查',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '检查 Google、OpenAI 等海外网站，未连通不影响整体网络状态判断',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),

        // 国际网络卡片列表
        _buildTargetCard(
          context,
          targets: NetworkDiagService.defaultInternationalTargets,
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Widget _buildTargetCard(
    BuildContext context, {
    required List<NetworkProbeTarget> targets,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: targets.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final target = targets[index];
          final result = _results.firstWhere(
            (r) => r.target.host == target.host,
            orElse: () => NetworkProbeResult(
              target: target,
              isSuccess: false,
              latencyMs: -1,
            ),
          );

          final isTested = _results.any((r) => r.target.host == target.host);
          final latencyColor = _getLatencyColor(result.latencyMs, result.isSuccess);

          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                // 类型标记
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppRadius.badge),
                  ),
                  child: Text(
                    target.type.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                // 名称与目标
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(target.name, style: theme.textTheme.bodyMedium),
                      Text(
                        result.ip != null
                            ? '${target.host} (${result.ip})'
                            : target.host,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // 延迟数值或状态
                if (!isTested && _isTesting)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (result.isSuccess)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: latencyColor.withValues(
                        alpha: isDark ? 0.25 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.badge),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: latencyColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${result.latencyMs} ms',
                          style: AppText.captionSm.copyWith(
                            color: latencyColor,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isTested && !result.isSuccess)
                  Text(
                    target.type == ProbeTargetType.international
                        ? '未连通/受阻'
                        : (result.errorMsg ?? '失败'),
                    style: AppText.captionSm.copyWith(
                      color: target.type == ProbeTargetType.international
                          ? colorScheme.outline
                          : AppTheme.errorRed,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
                  Text(
                    '等待检测',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
