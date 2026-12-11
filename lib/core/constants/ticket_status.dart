import '../../fy/fy_colors.dart';

/// 工单状态在新界面里的文字。
String ticketStatusLabel(String status) => switch (status) {
  'Pending' => '待分配',
  'Repairing' => '维修中',
  'UserConfirming' => '等待用户确认',
  'TechConfirming' => '等待技术员确认',
  'Done' => '已完成',
  'Closed' => '已关闭',
  'Canceled' => '已取消',
  _ => status,
};

/// 工单状态在新界面里的色调。强调色留给“要处理”，这里只用语义色。
FyTone ticketStatusTone(String status) => switch (status) {
  'Pending' => FyTone.info,
  'Repairing' => FyTone.work,
  'UserConfirming' || 'TechConfirming' => FyTone.warn,
  'Done' => FyTone.ok,
  'Closed' => FyTone.danger,
  _ => FyTone.neutral,
};

/// 日期写成 `2026.10.12`；服务端给的是 `2026-10-12 23:11:06`。
String fyDate(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final date = raw.length >= 10 ? raw.substring(0, 10) : raw;
  return date.replaceAll('-', '.');
}
