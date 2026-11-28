import '../../core/constants/overhaul_constants.dart';

/// 大修工单列表项（orders.list / technician.orders / customer_lookup 返回）。
/// 字段以 2026-11 服务端实测响应为准，fromJson 全防御式解析。
class OverhaulOrder {
  final int id;
  final String orderNo;
  final String stationNo; // 录入工位：1（奇数号）/ 4（偶数号）
  final String status;
  final String customerName;
  final String customerPhone; // 技术员/值班端可见完整号
  final String customerPhoneMask; // 机主查询等脱敏号
  final String backupPhone;
  final String customerQq;
  final String gender;
  final String college;
  final String dormitory;
  final String studentId;
  final String deviceType;
  final String deviceModel;
  final String accessories;
  final String existingDamage;
  final int confirmedOutOfWarranty; // 1 已过保 / 0 保修期内
  final List<String> serviceTypes;
  final String allowReinstall; // 是 / 否
  final String allowFormat; // 是 / 否
  final String importantData;
  final String problemDescription;
  final String repairNotes;
  final String notes;
  final String bootPassword;
  final String activityName;
  final String activityDate;
  final String activityLocation;
  final int technicianId;
  final String technicianName;
  final bool smsSent;
  final Map<String, int> evidenceCounts; // node -> total
  final String createdAt;
  final String updatedAt;
  final String completedAt;
  final String cancelledAt;
  final int matchedByBackup; // 机主查询：经备用联系人号命中
  final String backupPhoneMask;

  OverhaulOrder({
    required this.id,
    required this.orderNo,
    required this.stationNo,
    required this.status,
    required this.customerName,
    required this.customerPhone,
    required this.customerPhoneMask,
    required this.backupPhone,
    required this.customerQq,
    required this.gender,
    required this.college,
    required this.dormitory,
    required this.studentId,
    required this.deviceType,
    required this.deviceModel,
    required this.accessories,
    required this.existingDamage,
    required this.confirmedOutOfWarranty,
    required this.serviceTypes,
    required this.allowReinstall,
    required this.allowFormat,
    required this.importantData,
    required this.problemDescription,
    required this.repairNotes,
    required this.notes,
    required this.bootPassword,
    required this.activityName,
    required this.activityDate,
    required this.activityLocation,
    required this.technicianId,
    required this.technicianName,
    required this.smsSent,
    required this.evidenceCounts,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
    required this.cancelledAt,
    required this.matchedByBackup,
    required this.backupPhoneMask,
  });

  factory OverhaulOrder.fromJson(Map<String, dynamic> json) {
    return OverhaulOrder(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      orderNo: json['order_no']?.toString() ?? '',
      stationNo: json['station_no']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      customerName: json['customer_name']?.toString() ?? '',
      customerPhone: json['customer_phone']?.toString() ?? '',
      customerPhoneMask: json['customer_phone_mask']?.toString() ?? '',
      backupPhone: json['backup_phone']?.toString() ?? '',
      customerQq: json['customer_qq']?.toString() ?? '',
      gender: json['gender']?.toString() ?? '',
      college: json['college']?.toString() ?? '',
      dormitory: json['dormitory']?.toString() ?? '',
      studentId: json['student_id']?.toString() ?? '',
      deviceType: json['device_type']?.toString() ?? '',
      deviceModel: json['device_model']?.toString() ?? '',
      accessories: json['accessories']?.toString() ?? '',
      existingDamage: json['existing_damage']?.toString() ?? '',
      confirmedOutOfWarranty:
          int.tryParse(json['confirmed_out_of_warranty']?.toString() ?? '') ??
          0,
      serviceTypes: parseServiceTypes(json['service_types']),
      allowReinstall: json['allow_reinstall']?.toString() ?? '',
      allowFormat: json['allow_format']?.toString() ?? '',
      importantData: json['important_data']?.toString() ?? '',
      problemDescription: json['problem_description']?.toString() ?? '',
      repairNotes: json['repair_notes']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      bootPassword: json['boot_password']?.toString() ?? '',
      activityName: json['activity_name']?.toString() ?? '',
      activityDate: json['activity_date']?.toString() ?? '',
      activityLocation: json['activity_location']?.toString() ?? '',
      technicianId: int.tryParse(json['technician_id']?.toString() ?? '') ?? 0,
      technicianName: json['technician_name']?.toString() ?? '',
      smsSent: json['sms_sent']?.toString() == '1' || json['sms_sent'] == true,
      evidenceCounts: parseEvidenceCounts(json['evidence_counts']),
      createdAt: json['created_at']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
      completedAt: json['completed_at']?.toString() ?? '',
      cancelledAt: json['cancelled_at']?.toString() ?? '',
      matchedByBackup:
          int.tryParse(json['matched_by_backup']?.toString() ?? '') ?? 0,
      backupPhoneMask: json['backup_phone_mask']?.toString() ?? '',
    );
  }

  /// 是/否 授权字段的展示归一化（服务端存 1/0，接机表单发 是/否；
  /// 对齐网页端 boolText：空值显示「未指定」）
  static String boolTextOf(String raw) {
    if (raw.isEmpty) return '未指定';
    return int.tryParse(raw) == 1 ? '是' : '否';
  }

  String get allowReinstallText => boolTextOf(allowReinstall);

  String get allowFormatText => boolTextOf(allowFormat);

  /// service_types 兼容三种形态：JSON 数组字符串 / 逗号分隔字符串 / 已是数组
  /// （对齐网页端 parseServiceTypes）
  static List<String> parseServiceTypes(dynamic value) {
    if (value == null) return const [];
    if (value is List) return value.map((e) => e.toString()).toList();
    final text = value.toString().trim();
    if (text.isEmpty) return const [];
    // JSON 数组字符串（服务端实际形态）：直接提取引号内内容
    if (text.startsWith('[')) {
      final matches = RegExp(r'"((?:[^"\\]|\\.)*)"').allMatches(text);
      if (matches.isNotEmpty) {
        return matches
            .map((m) => (m.group(1) ?? '').replaceAll(r'\"', '"'))
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }
    return text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// evidence_counts 形如 {"intake": {"total": 5}, "pre_repair": {"total": 2}}
  static Map<String, int> parseEvidenceCounts(dynamic value) {
    final result = <String, int>{};
    if (value is Map) {
      value.forEach((key, row) {
        if (row is Map) {
          result[key.toString()] =
              int.tryParse(row['total']?.toString() ?? '') ?? 0;
        }
      });
    }
    return result;
  }

  /// 某留证节点已存数量
  int evidenceCount(String node) => evidenceCounts[node] ?? 0;

  bool get isActive => OverhaulConstants.activeStatuses.contains(status);

  bool get isWaitingAssignment => status == OverhaulConstants.statusWaitingAssignment;

  bool get isRepairing => status == OverhaulConstants.statusRepairing;

  bool get isReadyForPickup => status == OverhaulConstants.statusReadyForPickup;

  bool get isNotified => status == OverhaulConstants.statusNotified;

  bool get isOutOfWarranty => confirmedOutOfWarranty == 1;

  String get ownerLine =>
      '$customerName ${customerPhone.isNotEmpty ? customerPhone : customerPhoneMask}'
          .trim();

  String get deviceLine => '$deviceType $deviceModel'.trim();

  String get activityLine => [
        activityName,
        activityDate,
        activityLocation,
      ].where((s) => s.isNotEmpty).join(' · ');
}
