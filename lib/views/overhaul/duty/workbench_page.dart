import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';
import 'dispatch_page.dart';
import 'intake_page.dart';
import 'service_page.dart';

/// 值班工作台：当前活动 + 队列快照 + 三个工位入口。
/// 工位可用性按角色守卫：admin/duty 全开，intake/dispatcher/service 各自可用。
/// 工位页为独立 fy 二级页，点入口整页推入，返回后刷新队列快照。
class DutyWorkbenchPage extends StatefulWidget {
  const DutyWorkbenchPage({super.key, this.initialTab = DutyTab.dashboard});

  final DutyTab initialTab;

  @override
  State<DutyWorkbenchPage> createState() => _DutyWorkbenchPageState();
}

enum DutyTab { dashboard, intake, dispatch, service }

class _DutyWorkbenchPageState extends State<DutyWorkbenchPage> {
  DutyTab _tab = DutyTab.dashboard;
  OverhaulDashboard? _dashboard;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _load();
    if (_tab != DutyTab.dashboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openStation(_tab);
      });
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await OverhaulApiService().dashboardStats();
    if (!mounted) return;
    setState(() {
      _dashboard = res.success ? res.data : null;
      _loading = false;
    });
    if (!res.success && (res.statusCode == 401 || res.statusCode == 403)) {
      showFyToast(
        context,
        res.message ?? '登录已失效，请重新登录',
        tone: FyTone.danger,
      );
    }
  }

  /// 推入工位二级页；返回工作台后刷新队列快照。
  Future<void> _openStation(DutyTab tab) async {
    _tab = tab;
    final page = switch (tab) {
      DutyTab.intake => const IntakePage(),
      DutyTab.dispatch => const DispatchPage(),
      DutyTab.service => const ServicePage(),
      DutyTab.dashboard => null,
    };
    if (page == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final staff = overhaul.staff;
    final role = staff?.role ?? '';

    final stations = <_StationSpec>[
      _StationSpec(
        tab: DutyTab.intake,
        no: '01',
        station: '1/4 号位',
        title: '接机位',
        desc: '录入新订单 · 双工位发号',
        enabled: OverhaulConstants.canUseAllStations(role) || role == 'intake',
        snapshot: (stats) => '待分配 ${stats?.waitingAssignment ?? '-'}',
      ),
      _StationSpec(
        tab: DutyTab.dispatch,
        no: '02',
        station: '6 号位',
        title: '技术员取机位',
        desc: '分配技术员 · 生成领取二维码',
        enabled:
            OverhaulConstants.canUseAllStations(role) || role == 'dispatcher',
        snapshot: (stats) => '待分配 ${stats?.waitingAssignment ?? '-'}',
      ),
      _StationSpec(
        tab: DutyTab.service,
        no: '03',
        station: '5 号位',
        title: '机主取机位',
        desc: '短信通知 · 登记修完 · 确认取机',
        enabled: OverhaulConstants.canUseAllStations(role) || role == 'service',
        snapshot: (stats) =>
            '维修中 ${stats?.repairing ?? '-'} · 待通知 ${stats?.readyForPickup ?? '-'}',
      ),
    ];

    return FyPage(
      en: 'DUTY',
      title: '值班工作台',
      actions: [
        FyIconButton(icon: Icons.refresh, label: '刷新', onTap: _load),
        FyIconButton(
          icon: Icons.swap_horiz,
          label: '切换身份',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      body: FyBody(onRefresh: _load, children: _buildDashboard(stations)),
    );
  }

  List<Widget> _buildDashboard(List<_StationSpec> stations) {
    final overhaul = context.watch<OverhaulProvider>();
    final staff = overhaul.staff;
    final stats = _dashboard;

    return [
      // 当前活动 + 身份
      FyPanel(
        accentEdge: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FyMono(
              '${staff?.displayName ?? ''}（${staff?.label ?? ''}）',
              size: 11,
            ),
            const SizedBox(height: 6),
            Text(
              _loading ? '加载中...' : stats?.activityLine ?? '未设置当前活动',
              style: FyType.text(16, weight: 700, color: FyColors.of(context).ink),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      // 队列快照：大数字看板
      FySection(
        en: 'QUEUE',
        cn: '队列快照',
        first: true,
        children: [
          FyPanel(
            child: _loading
                ? const Row(
                    children: [
                      Expanded(child: FySkeleton(height: 44)),
                      SizedBox(width: 16),
                      Expanded(child: FySkeleton(height: 44)),
                      SizedBox(width: 16),
                      Expanded(child: FySkeleton(height: 44)),
                      SizedBox(width: 16),
                      Expanded(child: FySkeleton(height: 44)),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: FyStat('${stats?.waitingAssignment ?? 0}', '待分配')),
                      Expanded(child: FyStat('${stats?.assigned ?? 0}', '待维修')),
                      Expanded(child: FyStat('${stats?.repairing ?? 0}', '维修中')),
                      Expanded(child: FyStat('${stats?.completed ?? 0}', '已完成')),
                    ],
                  ),
          ),
        ],
      ),
      // 工位入口
      FySection(
        en: 'STATIONS',
        cn: '工位入口',
        children: [
          for (final station in stations)
            FyNumberedRow(
              no: station.no,
              title: '${station.station} ${station.title}',
              subtitle: station.desc,
              onTap: station.enabled ? () => _openStation(station.tab) : null,
              trailing: station.enabled
                  ? FyMono(
                      station.snapshot(_dashboard),
                      size: 11,
                    )
                  : Icon(Icons.lock_outline, size: 16, color: FyColors.of(context).dim),
            ),
        ],
      ),
    ];
  }
}

class _StationSpec {
  const _StationSpec({
    required this.tab,
    required this.no,
    required this.station,
    required this.title,
    required this.desc,
    required this.enabled,
    required this.snapshot,
  });

  final DutyTab tab;
  final String no;
  final String station;
  final String title;
  final String desc;
  final bool enabled;
  final String Function(OverhaulDashboard?) snapshot;
}
