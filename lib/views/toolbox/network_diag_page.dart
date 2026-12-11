import 'dart:async';

import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/network_diag_service.dart';

/// 本机网络检查：顺序探测国内/校内节点与国际站点，实时显示每个节点的结果。
/// 国际节点不参与整体评级（被墙不代表断网）。
class NetworkDiagPage extends StatefulWidget {
  const NetworkDiagPage({super.key});

  @override
  State<NetworkDiagPage> createState() => _NetworkDiagPageState();
}

class _NetworkDiagPageState extends State<NetworkDiagPage> {
  final NetworkDiagService _service = NetworkDiagService();
  StreamSubscription<NetworkProbeResult>? _sub;

  final Map<String, NetworkProbeResult> _results = {};
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _start() {
    _sub?.cancel();
    setState(() {
      _testing = true;
      _results.clear();
    });
    _sub = _service.probeAllStream().listen((result) {
      if (!mounted) return;
      setState(() => _results[result.target.host] = result);
      if (mounted && _results.length >= _allTargets.length) {
        setState(() => _testing = false);
      }
    });
  }

  List<NetworkProbeTarget> get _allTargets => [
    ...NetworkDiagService.defaultDomesticTargets,
    ...NetworkDiagService.defaultInternationalTargets,
  ];

  NetworkProbeResult? _resultFor(NetworkProbeTarget target) =>
      _results[target.host];

  @override
  Widget build(BuildContext context) {
    final summary = _service.evaluate(_results.values.toList());
    return FyPage(
      en: 'NETWORK',
      title: '本机网络检查',
      body: FyBody(
        maxWidth: 860,
        children: [
          _SummaryCard(summary: summary, testing: _testing, onRerun: _start),
          const SizedBox(height: 24),
          _sectionHeader(
            'DOMESTIC',
            '国内与校内网络节点',
            counter: _testing
                ? '探测中 ${_results.length}/${_allTargets.length}...'
                : null,
          ),
          const SizedBox(height: 10),
          for (final target in NetworkDiagService.defaultDomesticTargets)
            _probeRow(target),
          const SizedBox(height: 24),
          _sectionHeader('INTERNATIONAL', '国际网络检查'),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '检查 Google、OpenAI 等海外网站，未连通不影响整体网络状态判断',
              style: FyType.text(
                12,
                color: FyColors.of(context).dim,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final target in NetworkDiagService.defaultInternationalTargets)
            _probeRow(target),
        ],
      ),
    );
  }

  Widget _sectionHeader(String en, String cn, {String? counter}) {
    final c = FyColors.of(context);
    return Row(
      children: [
        Container(width: 14, height: 3, color: c.mark),
        const SizedBox(width: 8),
        FyEyebrow(en),
        const SizedBox(width: 10),
        Text(cn, style: FyType.disp(15, weight: 700, color: c.ink)),
        if (counter != null) ...[
          const SizedBox(width: 10),
          FyMono(counter, size: 11),
        ],
      ],
    );
  }

  Widget _probeRow(NetworkProbeTarget target) {
    final c = FyColors.of(context);
    final result = _resultFor(target);
    final tested = result != null;
    final success = tested && result.isSuccess;

    // 右侧状态
    Widget status;
    if (!tested) {
      status = Text('等待检测', style: FyType.mono(12, color: c.dim));
    } else if (success) {
      final ms = result.latencyMs;
      status = FyMono('$ms ms', size: 12, color: c.ink);
    } else {
      final text = result.isInternationalTarget
          ? '未连通/受阻'
          : (result.errorMsg ?? '失败');
      status = FyMono(text, size: 12, color: c.dim);
    }

    return FyPressRow(
      accentBar: false,
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FyTag(target.type.label),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  target.name,
                  style: FyType.text(14, weight: 600, color: c.ink),
                ),
              ),
              if (!tested && _testing)
                const SizedBox(width: 60, child: FyProgress())
              else
                status,
            ],
          ),
          const SizedBox(height: 2),
          Text(
            result?.ip != null && result!.ip!.isNotEmpty
                ? '${target.host} (${result.ip})'
                : target.host,
            style: FyType.mono(11, color: c.dim),
          ),
          if (tested && !success && !result.isInternationalTarget)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                result.errorMsg ?? '失败',
                style: FyType.text(12, color: c.danger, height: 1.3),
              ),
            ),
        ],
      ),
    );
  }
}

extension on NetworkProbeResult {
  /// 国际目标失败时的文案口径不同（受阻 ≠ 故障）
  bool get isInternationalTarget =>
      target.type == ProbeTargetType.international;
}

/// 总评卡：状态图标 + 评级 + 平均延迟 + 重新检查。
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.testing,
    required this.onRerun,
  });

  final NetworkHealthSummary summary;
  final bool testing;
  final VoidCallback onRerun;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final (icon, tone) = switch (summary.status) {
      HealthStatus.excellent => (Icons.verified_outlined, FyTone.ok),
      HealthStatus.good => (Icons.check_circle_outline, FyTone.info),
      HealthStatus.highLatency => (Icons.speed_outlined, FyTone.warn),
      HealthStatus.needAuth => (Icons.vpn_lock_outlined, FyTone.warn),
      HealthStatus.offline => (Icons.cloud_off_outlined, FyTone.danger),
      HealthStatus.unknown => (Icons.network_check_outlined, FyTone.neutral),
    };
    final flag = fyToneColor(c, tone);
    return FyPanel(
      accentEdge: tone == FyTone.ok || tone == FyTone.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 26, color: flag),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  summary.title,
                  style: FyType.disp(17, weight: 700, color: c.ink),
                ),
              ),
              if (summary.avgLatencyMs != null)
                FyMono(
                  '${summary.avgLatencyMs} ms 均延迟',
                  size: 12,
                  color: c.dim,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summary.description,
            style: FyType.text(13, color: c.ink2, height: 1.5),
          ),
          const SizedBox(height: 16),
          FyButton(
            testing ? '正在深度检查中...' : '重新检查网络',
            expand: true,
            busy: testing,
            onPressed: testing ? null : onRerun,
          ),
        ],
      ),
    );
  }
}
