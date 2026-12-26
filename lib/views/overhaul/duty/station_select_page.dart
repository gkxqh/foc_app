import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../fy/fy.dart';
import '../../../providers/overhaul_provider.dart';
import 'workbench_page.dart';

/// 现场自助上岗：选择值班位（v2.1.0 / v9 §7.3）。
/// 沿用大修既有 Fy 设计系统：FyPage + FyBody + FyPair + FyPanel + FyChip + FyButton。
class StationSelectPage extends StatefulWidget {
  const StationSelectPage({
    super.key,
    required this.stations,
    required this.allowSelfCheckin,
  });

  final List<String> stations;
  final bool allowSelfCheckin;

  @override
  State<StationSelectPage> createState() => _StationSelectPageState();
}

class _StationSelectPageState extends State<StationSelectPage> {
  String? _station;
  bool _submitting = false;

  static const _stationLabels = <String, String>{
    'intake': '接机登记',
    'dispatch': '派单台',
    'service': '服务台',
    'tech': '技术区',
  };

  String _label(String key) => _stationLabels[key] ?? key;

  Future<void> _confirm() async {
    final station = _station;
    if (_submitting || station == null) return;
    setState(() => _submitting = true);
    try {
      final res = await context
          .read<OverhaulProvider>()
          .staffAutoLogin(station: station);
      if (!mounted) return;
      if (res.success) {
        Navigator.of(context).pushReplacement(
          FyPageRoute(builder: (_) => const DutyWorkbenchPage()),
        );
      } else {
        showFyToast(context, res.message ?? '上岗失败，请重试', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'ON DUTY',
      title: '现场上岗',
      body: FyBody(
        maxWidth: 480,
        children: [
          const SizedBox(height: 24),
          FyPair('STATION', '选择值班位'),
          const SizedBox(height: 4),
          FyMono('凭云上飞扬账号一键上岗，无需值班码', size: 11),
          const SizedBox(height: 18),
          FyPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.allowSelfCheckin) ...[
                  FyNotice(
                    '当前活动未开启现场自助上岗，请联系现场管理员开启后再选择值班位。',
                    tone: FyTone.warn,
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  '值班位',
                  style: FyType.text(14, weight: 500, color: c.ink2),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final station in widget.stations)
                      FyChip(
                        _label(station),
                        selected: _station == station,
                        onTap: (_) => setState(() => _station = station),
                      ),
                  ],
                ),
                if (widget.stations.isEmpty) ...[
                  const SizedBox(height: 8),
                  FyEmpty('当前账号暂无可用值班位'),
                ],
                const SizedBox(height: 20),
                FyButton(
                  _submitting ? '上岗中...' : '确认上岗',
                  large: true,
                  expand: true,
                  busy: _submitting,
                  onPressed: _submitting || _station == null || !widget.allowSelfCheckin
                      ? null
                      : _confirm,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
