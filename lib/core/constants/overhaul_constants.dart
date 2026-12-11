/// 飞扬大修系统（线下集中维修活动）常量。
/// 后端为独立站点 focapp.feiyang.ac.cn/public/newrepair（PHP session 会话），
/// 与 focapi 主后端无关；route 字典以 2026-11 服务端前端源码为准。
class OverhaulConstants {
  OverhaulConstants._();

  /// 大修 API 入口：所有业务请求形如 `?route=<name>&<query>`
  static const String apiEntry =
      'https://focapp.feiyang.ac.cn/public/newrepair/api/index.php';

  /// 大修网页端入口（领取二维码的扫码落点，仅用于 token 提取识别）
  static const String webEntry =
      'https://focapp.feiyang.ac.cn/public/newrepair/index.html';

  // ===== 工单状态机 =====
  static const String statusWaitingAssignment = 'waiting_assignment';
  static const String statusAssigned = 'assigned';
  static const String statusRepairing = 'repairing';
  static const String statusReadyForPickup = 'ready_for_pickup';
  static const String statusNotified = 'notified';
  static const String statusCompleted = 'completed';
  static const String statusCancelled = 'cancelled';

  /// 状态中文标签（与网页端 statusLabel 一致）
  static const Map<String, String> statusLabels = {
    statusWaitingAssignment: '待技术员接机',
    statusAssigned: '已分配',
    statusRepairing: '维修中',
    statusReadyForPickup: '待通知',
    statusNotified: '待取机',
    statusCompleted: '已完成',
    statusCancelled: '已取消',
  };

  static String statusLabel(String status) =>
      statusLabels[status] ?? '未知状态';

  /// 技术员「进行中」维修单的状态集合
  static const List<String> activeStatuses = [statusAssigned, statusRepairing];

  // ===== 留证节点 =====
  static const String nodeIntake = 'intake'; // 接机留证
  static const String nodeDispatch = 'dispatch'; // 派单留证
  static const String nodePreRepair = 'pre_repair'; // 开工前留证
  static const String nodePostRepair = 'post_repair'; // 维修完成留证
  static const String nodeReceive = 'receive'; // 收机留证
  static const String nodeReturn = 'return'; // 取机留证

  static const Map<String, String> evidenceNodeLabels = {
    nodeIntake: '接机留证',
    nodeDispatch: '派单留证',
    nodePreRepair: '开工前留证',
    nodePostRepair: '维修完成留证',
    nodeReceive: '收机留证',
    nodeReturn: '取机留证',
  };

  static String evidenceNodeLabel(String node) =>
      evidenceNodeLabels[node] ?? node;

  // ===== 维修结果 =====
  static const Map<String, String> repairResultLabels = {
    'fixed': '已修复',
    'partially_fixed': '部分修复',
    'unfixed': '未修复',
    'needs_followup': '需后续处理',
  };

  static String repairResultLabel(String? result) =>
      repairResultLabels[result] ?? '未记录';

  // ===== 技术员分配状态 =====
  static const Map<String, String> assignmentStatusLabels = {
    'active': '当前分配',
    'transferred': '已转单',
    'closed': '已关闭',
    'cancelled': '已取消',
  };

  static String assignmentStatusLabel(String? status) =>
      assignmentStatusLabels[status] ?? '未知';

  // ===== 短信发送状态 =====
  static const Map<String, String> smsStatusLabels = {
    'manual_sent': '已手动发送',
    'sent': '已发送',
    'pending': '待发送',
    'failed': '发送失败',
    'generated': '已生成',
  };

  static String smsStatusLabel(String? status) =>
      smsStatusLabels[status] ?? '未记录';

  // ===== 所需服务（接机表单多选项，提交为 service_type[] 数组） =====
  static const List<String> serviceTypeOptions = [
    '硬件初级检修',
    '拆机清洁',
    '数据恢复',
    '软件、驱动安装',
    '病毒清除、系统修复',
    '系统优化',
  ];

  // ===== 设备类型（接机表单下拉） =====
  static const List<String> deviceTypeOptions = ['台式机', '笔记本', '一体机', '其他'];

  // ===== 接机强制留证 5 拍（A/B/C/D 面 + 开机画面） =====
  static const List<String> intakeShotLabels = [
    'A面',
    'B面',
    'C面',
    'D面',
    '开机正常画面',
  ];

  // ===== 值班角色 =====
  /// role 原值：admin / intake / dispatcher / service / duty / viewer
  static const Map<String, String> staffRoleLabels = {
    'admin': '管理员',
    'intake': '录入',
    'dispatcher': '领取机器',
    'service': '取机',
    'viewer': '查看',
    'duty': '现场值班',
  };

  static String staffRoleLabel(String? role) =>
      staffRoleLabels[role] ?? role ?? '';

  /// 现场全工位可用角色（与网页端 canUseOnsite 一致）
  static bool canUseAllStations(String? role) =>
      role == 'admin' || role == 'duty';

  /// claim 领取码规则（网页端 claimTokenFrom）：
  /// 纯 token 为 16-64 位字母数字；否则按 URL 解析 ?claim=（含 hash 路由）。
  static String? extractClaimToken(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (RegExp(r'^[A-Za-z0-9]{16,64}$').hasMatch(text)) return text;
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    // hash 路由形如 .../index.html#/tech?claim=xxx
    final hash = uri.fragment;
    final qIndex = hash.indexOf('?');
    if (qIndex >= 0) {
      final params = Uri.splitQueryString(hash.substring(qIndex + 1));
      final fromHash = params['claim'];
      if (fromHash != null && fromHash.isNotEmpty) return fromHash;
    }
    final fromQuery = uri.queryParameters['claim'];
    if (fromQuery != null && fromQuery.isNotEmpty) return fromQuery;
    return null;
  }

  /// 维修记录草稿的本地存储 key
  static String repairDraftKey(int orderId) =>
      'overhaul_repair_draft_$orderId';

  /// 接机登记草稿的本地存储 key（与维修草稿同一命名模式；
  /// 照片不进草稿——单号在提交时才生成，重进页面需重拍 5 张留证）
  static const String intakeDraftKey = 'overhaul_intake_draft';
}
