import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../views/activity/activity_page.dart';
import '../views/tickets/tickets_page.dart';
import '../views/overhaul/overhaul_home_page.dart';
import '../views/toolbox/toolbox_page.dart';
import '../views/volunteer/volunteer_page.dart';
import '../views/wiki/wiki_home_page.dart';

/// 「服务」页的一个条目。
class FyService {
  const FyService({
    required this.en,
    required this.zh,
    required this.subtitle,
    required this.open,
    this.released = true,
  });

  /// 英文短标（REPAIR）
  final String en;

  /// 中文名（报修与工单）
  final String zh;

  final String subtitle;
  final WidgetBuilder open;

  /// 未开放的条目只在 debug 构建里出现，标“筹备中”且不可点。
  final bool released;
}

/// 全部服务，按展示顺序。
///
/// 报修与工单、大修、工具箱、活动目前指向尚未重建的旧页面，
/// 各模块重建后把 `open` 换成新页面即可。论坛是预留位，模块做完再把
/// [FyService.released] 置为真；志愿积分（一期只读）与 Wiki 已开放。
List<FyService> fyServices() => [
  FyService(
    en: 'REPAIR & TICKETS',
    zh: '报修与工单',
    subtitle: '发起报修、查看进度、技术员接单',
    open: (context) => const TicketsPage(),
  ),
  FyService(
    en: 'OVERHAUL',
    zh: '大修',
    subtitle: '线下集中维修活动',
    open: (context) => const OverhaulHomePage(),
  ),
  FyService(
    en: 'TOOLBOX',
    zh: '工具箱',
    subtitle: '软件下载、排障命令、网络检查',
    open: (context) => const ToolboxPage(),
  ),
  FyService(
    en: 'EVENTS',
    zh: '活动',
    subtitle: '社团活动与现场抽奖',
    open: (context) => const ActivityPage(),
  ),
  FyService(
    en: 'WIKI',
    zh: '知识库',
    subtitle: '维修、网络与技术手册，离线可查',
    open: (context) => const WikiHomePage(),
  ),
  FyService(
    en: 'VOLUNTEER POINTS',
    zh: '志愿积分',
    subtitle: '志愿时长、积分明细与审批进度',
    open: (context) => const VolunteerPage(),
  ),
  FyService(
    en: 'FORUM',
    zh: '论坛',
    subtitle: '交流与讨论',
    released: false,
    open: (context) => const SizedBox.shrink(),
  ),
];

/// 「服务」页实际展示的条目：已开放的，加上 debug 构建里的未开放条目。
List<FyService> visibleFyServices() {
  final all = fyServices();
  if (kDebugMode) return all;
  return all.where((s) => s.released).toList();
}
