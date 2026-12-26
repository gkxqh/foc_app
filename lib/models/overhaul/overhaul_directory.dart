library;

// 大修系统其余领域模型：技术员 / 活动 / 值班码 / 统计 / 工作台。
// 均为轻量只读模型，fromJson 防御式解析。

import '../../core/constants/overhaul_constants.dart';

class OverhaulTechnician {
  final int id;
  final String displayName;
  final String phone;
  final String campus;
  final String bindToken; // 自助绑定码（bind_token 生成后返回）
  final String createdAt;

  OverhaulTechnician({
    required this.id,
    required this.displayName,
    required this.phone,
    required this.campus,
    required this.bindToken,
    required this.createdAt,
  });

  factory OverhaulTechnician.fromJson(Map<String, dynamic> json) {
    return OverhaulTechnician(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      displayName: json['display_name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      campus: json['campus']?.toString() ?? '',
      bindToken: json['bind_token']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class OverhaulActivity {
  final int id;
  final String name;
  final String activityDate;
  final String location;
  final int isCurrent; // 1 = 当前活动
  final int isLocked; // 1 = 已锁定（关闭接机开单）
  final int orderCount;
  final String createdAt;

  OverhaulActivity({
    required this.id,
    required this.name,
    required this.activityDate,
    required this.location,
    required this.isCurrent,
    required this.isLocked,
    required this.orderCount,
    required this.createdAt,
  });

  factory OverhaulActivity.fromJson(Map<String, dynamic> json) {
    return OverhaulActivity(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      name: json['name']?.toString() ?? '',
      activityDate: json['activity_date']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      isCurrent: _intOf(json['is_current']),
      isLocked: _intOf(json['is_locked']),
      orderCount: _intOf(json['order_count']),
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  static int _intOf(dynamic value) =>
      int.tryParse(value?.toString() ?? '') ?? 0;

  bool get getIsCurrent => isCurrent == 1;
  bool get getIsLocked => isLocked == 1;
}

class OverhaulShiftCode {
  final int id;
  final String code;
  final String label;
  final int disabled;
  final String createdAt;

  OverhaulShiftCode({
    required this.id,
    required this.code,
    required this.label,
    required this.disabled,
    required this.createdAt,
  });

  factory OverhaulShiftCode.fromJson(Map<String, dynamic> json) {
    final rawDisabled = json['disabled'];
    return OverhaulShiftCode(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      code: json['code']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      disabled: rawDisabled is bool
          ? (rawDisabled ? 1 : 0)
          : (int.tryParse(rawDisabled?.toString() ?? '') ?? 0),
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  bool get getDisabled => disabled == 1;
}

/// 技术员接单统计行（orders.tech_stats）
class OverhaulTechStatRow {
  final int rank;
  final int id;
  final String nickname;
  final String campus;
  final String phone;
  final int orderCount;
  final String hours; // 志愿时长（h）

  OverhaulTechStatRow({
    required this.rank,
    required this.id,
    required this.nickname,
    required this.campus,
    required this.phone,
    required this.orderCount,
    required this.hours,
  });

  factory OverhaulTechStatRow.fromJson(Map<String, dynamic> json) {
    return OverhaulTechStatRow(
      rank: int.tryParse(json['rank']?.toString() ?? '') ?? 0,
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      nickname: json['nickname']?.toString() ?? '',
      campus: json['campus']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      orderCount: int.tryParse(json['order_count']?.toString() ?? '') ?? 0,
      hours: json['hours']?.toString() ?? '0',
    );
  }
}

class OverhaulTechStats {
  final List<OverhaulTechStatRow> rows;
  final int summaryTechnicians;
  final int summaryOrders;

  OverhaulTechStats({
    required this.rows,
    required this.summaryTechnicians,
    required this.summaryOrders,
  });

  factory OverhaulTechStats.fromJson(Map<String, dynamic> json) {
    final rows = (json['rows'] as List?)
            ?.whereType<Map>()
            .map((e) => OverhaulTechStatRow.fromJson(e.cast<String, dynamic>()))
            .toList() ??
        const [];
    final summary = json['summary'];
    int technicians = 0;
    int orders = 0;
    if (summary is Map) {
      technicians =
          int.tryParse(summary['technicians']?.toString() ?? '') ?? 0;
      orders = int.tryParse(summary['orders']?.toString() ?? '') ?? 0;
    }
    return OverhaulTechStats(
      rows: rows,
      summaryTechnicians: technicians,
      summaryOrders: orders,
    );
  }
}

/// 工作台统计（dashboard.stats）：各状态单量 + 当前活动
class OverhaulDashboard {
  final int waitingAssignment;
  final int assigned;
  final int repairing;
  final int readyForPickup;
  final int notified;
  final int completed;
  final int cancelled;
  final String? activityName;
  final String? activityDate;
  final String? activityLocation;

  OverhaulDashboard({
    required this.waitingAssignment,
    required this.assigned,
    required this.repairing,
    required this.readyForPickup,
    required this.notified,
    required this.completed,
    required this.cancelled,
    this.activityName,
    this.activityDate,
    this.activityLocation,
  });

  factory OverhaulDashboard.fromJson(Map<String, dynamic> json) {
    final stats = (json['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    final activity = (json['activity'] as Map?)?.cast<String, dynamic>();
    int of(String key) => int.tryParse(stats[key]?.toString() ?? '') ?? 0;
    return OverhaulDashboard(
      waitingAssignment: of('waiting_assignment'),
      assigned: of('assigned'),
      repairing: of('repairing'),
      readyForPickup: of('ready_for_pickup'),
      notified: of('notified'),
      completed: of('completed'),
      cancelled: of('cancelled'),
      activityName: activity?['name']?.toString(),
      activityDate: activity?['activity_date']?.toString(),
      activityLocation: activity?['location']?.toString(),
    );
  }

  bool get hasActivity => activityName != null && activityName!.isNotEmpty;

  String get activityLine => activityName == null || activityName!.isEmpty
      ? '未设置当前活动'
      : [
          activityName,
          activityDate,
          activityLocation,
        ].where((s) => s != null && s.isNotEmpty).join(' · ');
}

/// auth.me 的会话信息
class OverhaulAuthState {
  final OverhaulStaff? staff;
  final OverhaulTechnicianSession? technician;

  OverhaulAuthState({this.staff, this.technician});

  factory OverhaulAuthState.fromJson(Map<String, dynamic> json) {
    final staffJson = json['staff'];
    final techJson = json['technician'];
    return OverhaulAuthState(
      staff: staffJson is Map
          ? OverhaulStaff.fromJson(staffJson.cast<String, dynamic>())
          : null,
      technician: techJson is Map
          ? OverhaulTechnicianSession.fromJson(techJson.cast<String, dynamic>())
          : null,
    );
  }
}

class OverhaulStaff {
  final String role;
  final String roleLabel;
  final String displayName;

  OverhaulStaff({
    required this.role,
    required this.roleLabel,
    required this.displayName,
  });

  factory OverhaulStaff.fromJson(Map<String, dynamic> json) {
    return OverhaulStaff(
      role: json['role']?.toString() ?? '',
      roleLabel: json['role_label']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
    );
  }

  /// 服务端 role_label 优先；缺失时回退到客户端角色字典
  String get label {
    if (roleLabel.isNotEmpty) return roleLabel;
    if (role.isEmpty) return '';
    return OverhaulConstants.staffRoleLabel(role);
  }
}

class OverhaulTechnicianSession {
  final int id;
  final String displayName;

  OverhaulTechnicianSession({
    required this.id,
    required this.displayName,
  });

  factory OverhaulTechnicianSession.fromJson(Map<String, dynamic> json) {
    return OverhaulTechnicianSession(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      displayName: json['display_name']?.toString() ?? '',
    );
  }
}

/// staff.auto_login 的响应：可用站位 + 现场自助上岗开关 + 当前已登记站位（v9 §7.3）。
class OverhaulStaffLoginResult {
  final List<String> stations;
  final bool allowSelfCheckin;
  final String? station;

  OverhaulStaffLoginResult({
    this.stations = const [],
    this.allowSelfCheckin = false,
    this.station,
  });

  factory OverhaulStaffLoginResult.fromJson(Map<String, dynamic> json) {
    final raw = json['stations'] ?? json['available_stations'];
    final stations = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final s = item?.toString() ?? '';
        if (s.isNotEmpty) stations.add(s);
      }
    } else if (raw is String && raw.isNotEmpty) {
      for (final s in raw.split(',')) {
        final trimmed = s.trim();
        if (trimmed.isNotEmpty) stations.add(trimmed);
      }
    }
    final flag = json['allow_self_checkin'] ?? json['allowSelfCheckin'];
    final rawStation = json['station']?.toString().trim();
    return OverhaulStaffLoginResult(
      stations: stations,
      allowSelfCheckin: flag == true ||
          flag == 1 ||
          flag?.toString() == '1' ||
          flag?.toString() == 'true',
      station: (rawStation == null || rawStation.isEmpty) ? null : rawStation,
    );
  }
}
