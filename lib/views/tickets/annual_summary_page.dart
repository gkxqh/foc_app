import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/tech_stats_model.dart';
import '../../services/config_service.dart';
import '../common/count_up_text.dart';

/// 技术员年度总结：直接从服务拉取统计，失败时明确报错而非伪装成空数据。
class AnnualSummaryPage extends StatefulWidget {
  const AnnualSummaryPage({super.key});

  @override
  State<AnnualSummaryPage> createState() => _AnnualSummaryPageState();
}

class _AnnualSummaryPageState extends State<AnnualSummaryPage> {
  final ConfigService _configService = ConfigService();
  TechSummaryModel? _summary;
  bool _isLoading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      final sum = await _configService.getTechSum();
      if (!mounted) return;
      setState(() {
        _summary = sum;
        _isLoading = false;
      });
    } catch (_) {
      // 加载失败需明确提示并可重试，不能以“0 台/暂无记录”伪装成空数据
      if (!mounted) return;
      setState(() {
        _loadFailed = true;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'ANNUAL',
      title: '技术员年度总结',
      body: _isLoading
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                FySkeleton(height: 140),
                SizedBox(height: 12),
                FySkeleton(height: 240),
              ],
            )
          : _loadFailed
          ? Center(
              child: FyEmpty(
                '年度总结加载失败，请检查网络后重试',
                action: FyButton(
                  '重新加载',
                  kind: FyButtonKind.ghost,
                  icon: Icons.refresh,
                  onPressed: _loadData,
                ),
              ),
            )
          : FyBody(
              children: [
                // 主数：真实数字当装饰，黄色名次编号同源
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 20,
                  ),
                  decoration: ShapeDecoration(
                    color: c.panel,
                    shape: FyCutBorder(topLeft: Fy.cutLarge),
                  ),
                  child: Column(
                    children: [
                      FyEyebrow('TOTAL ORDERS', slash: true),
                      const SizedBox(height: 10),
                      CountUpText(
                        _summary?.totalOrders ?? '0',
                        style: FyType.stat(c.ink, size: 64),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '感谢你为川大师生排忧解难！',
                        style: FyType.text(14, color: c.ink2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FyPanel(
                  child: Column(
                    children: [
                      _tile(
                        context,
                        Icons.access_time,
                        '初次接单时间',
                        _summary?.firstTime.isEmpty ?? true
                            ? '暂无记录'
                            : _summary!.firstTime,
                      ),
                      _tile(
                        context,
                        Icons.history,
                        '最近接单时间',
                        _summary?.lastTime.isEmpty ?? true
                            ? '暂无记录'
                            : _summary!.lastTime,
                      ),
                      _tile(
                        context,
                        Icons.timer_outlined,
                        '累计维修总时长',
                        _summary?.totalTime.isEmpty ?? true
                            ? '暂无记录'
                            : _summary!.totalTime,
                      ),
                      _tile(
                        context,
                        Icons.bolt_outlined,
                        '最短单台耗时',
                        _summary?.shortestTime.isEmpty ?? true
                            ? '暂无记录'
                            : _summary!.shortestTime,
                        last: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _tile(
    BuildContext context,
    IconData icon,
    String title,
    String value, {
    bool last = false,
  }) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: c.mark),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: FyType.text(14, color: c.dim)),
          ),
          Text(value, style: FyType.text(14, weight: 600, color: c.ink)),
        ],
      ),
    );
  }
}
