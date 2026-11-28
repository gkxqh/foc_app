import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import 'intake_page.dart';
import 'service_page.dart';
import 'dispatch_page.dart';

/// 值班工作台：当前活动 + 队列快照 + 三个工位入口。
/// 工位可用性按角色守卫：admin/duty 全开，intake/dispatcher/service 各自可用。
class DutyWorkbenchPage extends StatefulWidget {
  const DutyWorkbenchPage({super.key, this.initialTab = DutyTab.dashboard});

  final DutyTab initialTab;

  @override
  State<DutyWorkbenchPage> createState() => _DutyWorkbenchPageState();
}

enum DutyTab { dashboard, intake, dispatch, service }

class _DutyWorkbenchPageState extends State<DutyWorkbenchPage> {
  late DutyTab _tab;
  OverhaulDashboard? _dashboard;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _load();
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
      showAppSnackBar(context, res.message ?? '登录已失效，请重新登录',
          type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final staff = overhaul.staff;
    final role = staff?.role ?? '';

    final stations = <_StationSpec>[
      _StationSpec(
        tab: DutyTab.intake,
        station: '1/4 号位',
        title: '接机位',
        desc: '录入新订单 · 双工位发号',
        icon: Icons.post_add_rounded,
        color: AppTheme.primaryBlue,
        enabled: OverhaulConstants.canUseAllStations(role) || role == 'intake',
      ),
      _StationSpec(
        tab: DutyTab.dispatch,
        station: '6 号位',
        title: '技术员取机位',
        desc: '分配技术员 · 生成领取二维码',
        icon: Icons.outbox_rounded,
        color: AppTheme.warningOrange,
        enabled:
            OverhaulConstants.canUseAllStations(role) || role == 'dispatcher',
      ),
      _StationSpec(
        tab: DutyTab.service,
        station: '5 号位',
        title: '机主取机位',
        desc: '短信通知 · 登记修完 · 确认取机',
        icon: Icons.inbox_rounded,
        color: AppTheme.accentColor,
        enabled: OverhaulConstants.canUseAllStations(role) || role == 'service',
      ),
    ];

    // 工位页已嵌入化(无自带 AppBar),顶栏在此统一提供:
    // 工作台概览显示身份与全局操作,进入工位后切换为工位标题 + 返回
    final stationTitle = switch (_tab) {
      DutyTab.dashboard => null,
      DutyTab.intake => '1/4 号位 · 接机录入',
      DutyTab.dispatch => '6 号位 · 技术员取机',
      DutyTab.service => '5 号位 · 送还与取机',
    };

    return Scaffold(
      appBar: AppBar(
        leading: stationTitle != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: '返回工作台',
                onPressed: () => setState(() => _tab = DutyTab.dashboard),
              )
            : null,
        title: Text(
          stationTitle ??
              '${staff?.displayName ?? ''}（${staff?.label ?? ''}）',
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
          IconButton(
            icon: const Icon(Icons.swap_horiz_rounded),
            tooltip: '切换身份',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _tab == DutyTab.dashboard
          ? RefreshIndicator(
              onRefresh: _load,
              child: _buildBody(role, stations),
            )
          : _buildBody(role, stations),
    );
  }

  Widget _buildBody(String role, List<_StationSpec> stations) {
    switch (_tab) {
      case DutyTab.dashboard:
        return _buildDashboard(role, stations);
      case DutyTab.intake:
        return const IntakePage();
      case DutyTab.dispatch:
        return const DispatchPage();
      case DutyTab.service:
        return const ServicePage();
    }
  }

  Widget _buildDashboard(String role, List<_StationSpec> stations) {
    final stats = _dashboard;
    final queue = <(String, int?, Color)>[
      ('待分配', stats?.waitingAssignment, AppTheme.infoBlue),
      ('待维修', stats?.assigned, AppTheme.primaryDark),
      ('维修中', stats?.repairing, AppTheme.warningOrange),
      ('已完成', stats?.completed, AppTheme.accentColor),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // 当前活动
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.primaryBlue,
                AppTheme.primaryDark,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(AppRadius.modal),
            boxShadow: AppShadow.glow(AppTheme.primaryBlue),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_available_rounded,
                  color: Colors.white, size: 22),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '当前活动',
                      style: AppText.captionSm.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      _loading
                          ? '加载中...'
                          : stats?.activityLine ?? '未设置当前活动',
                      style: AppText.titleSm.copyWith(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        // 队列快照
        Row(
          children: queue
              .map(
                (item) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: item == queue.first ? 0 : AppSpacing.xs / 2,
                      right: item == queue.last ? 0 : AppSpacing.xs / 2,
                    ),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.md,
                        ),
                        child: Column(
                          children: [
                            Text(
                              item.$2 == null ? '-' : '${item.$2}',
                              style: AppText.titleLg.copyWith(
                                color: item.$3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.$1,
                              style: AppText.micro.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: AppSpacing.lg),
        // 工位入口
        ...stations.map((station) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Card(
              child: ListTile(
                onTap: station.enabled
                    ? () => setState(() => _tab = station.tab)
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: station.color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Icon(
                    station.icon,
                    color: station.enabled
                        ? station.color
                        : station.color.withValues(alpha: 0.35),
                  ),
                ),
                title: Text(
                  '${station.station} ${station.title}',
                  style: AppText.titleSm.copyWith(
                    color: station.enabled ? null : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
                subtitle: Text(
                  station.desc,
                  style: AppText.captionSm.copyWith(
                    color: station.enabled ? Theme.of(context).colorScheme.onSurfaceVariant : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
                trailing: station.enabled
                    ? const Icon(Icons.chevron_right_rounded)
                    : const Icon(Icons.lock_outline_rounded, size: 18),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _StationSpec {
  const _StationSpec({
    required this.tab,
    required this.station,
    required this.title,
    required this.desc,
    required this.icon,
    required this.color,
    required this.enabled,
  });

  final DutyTab tab;
  final String station;
  final String title;
  final String desc;
  final IconData icon;
  final Color color;
  final bool enabled;
}
