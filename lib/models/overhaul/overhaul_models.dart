import '../../core/constants/overhaul_constants.dart';
import 'overhaul_order.dart';

/// orders.detail 的完整结构：订单 + 分配/维修/取机/留证/短信五类记录
class OverhaulOrderDetail {
  final OverhaulOrder order;
  final List<OverhaulAssignment> assignments;
  final List<OverhaulRepairRecord> repairRecords;
  final List<OverhaulPickupRecord> pickupRecords;
  final List<OverhaulEvidence> evidence;
  final List<OverhaulSmsLog> smsLogs;

  OverhaulOrderDetail({
    required this.order,
    required this.assignments,
    required this.repairRecords,
    required this.pickupRecords,
    required this.evidence,
    required this.smsLogs,
  });

  factory OverhaulOrderDetail.fromJson(Map<String, dynamic> json) {
    return OverhaulOrderDetail(
      order: OverhaulOrder.fromJson(
        (json['order'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      assignments: _list(json['assignments'])
          .map((e) => OverhaulAssignment.fromJson(e))
          .toList(),
      repairRecords: _list(json['repair_records'])
          .map((e) => OverhaulRepairRecord.fromJson(e))
          .toList(),
      pickupRecords: _list(json['pickup_records'])
          .map((e) => OverhaulPickupRecord.fromJson(e))
          .toList(),
      evidence: _list(json['evidence'])
          .map((e) => OverhaulEvidence.fromJson(e))
          .toList(),
      smsLogs: _list(json['sms_logs'])
          .map((e) => OverhaulSmsLog.fromJson(e))
          .toList(),
    );
  }

  static List<Map<String, dynamic>> _list(dynamic value) {
    if (value is List) {
      return value
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    return const [];
  }
}

class OverhaulAssignment {
  final int id;
  final String technicianName;
  final String status;
  final String assignedAt;
  final String notes;

  OverhaulAssignment({
    required this.id,
    required this.technicianName,
    required this.status,
    required this.assignedAt,
    required this.notes,
  });

  factory OverhaulAssignment.fromJson(Map<String, dynamic> json) {
    return OverhaulAssignment(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      technicianName: json['technician_name']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      assignedAt: json['assigned_at']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
    );
  }

  String get statusLabel =>
      OverhaulConstants.assignmentStatusLabel(status);
}

class OverhaulRepairRecord {
  final int id;
  final String technicianName;
  final String result;
  final String submittedAt;
  final String diagnosis;
  final String solution;
  final String notes;
  final String technicianSignature; // PNG dataURL

  OverhaulRepairRecord({
    required this.id,
    required this.technicianName,
    required this.result,
    required this.submittedAt,
    required this.diagnosis,
    required this.solution,
    required this.notes,
    required this.technicianSignature,
  });

  factory OverhaulRepairRecord.fromJson(Map<String, dynamic> json) {
    return OverhaulRepairRecord(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      technicianName: json['technician_name']?.toString() ?? '',
      result: json['result']?.toString() ?? '',
      submittedAt: json['submitted_at']?.toString() ?? '',
      diagnosis: json['diagnosis']?.toString() ?? '',
      solution: json['solution']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      technicianSignature: json['technician_signature']?.toString() ?? '',
    );
  }

  String get resultLabel => OverhaulConstants.repairResultLabel(result);
}

class OverhaulPickupRecord {
  final int id;
  final String pickupTime;
  final String handlerName;
  final String notes;
  final String customerSignature; // PNG dataURL

  OverhaulPickupRecord({
    required this.id,
    required this.pickupTime,
    required this.handlerName,
    required this.notes,
    required this.customerSignature,
  });

  factory OverhaulPickupRecord.fromJson(Map<String, dynamic> json) {
    return OverhaulPickupRecord(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      pickupTime: json['pickup_time']?.toString() ?? '',
      handlerName: json['handler_name']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      customerSignature: json['customer_signature']?.toString() ?? '',
    );
  }
}

class OverhaulEvidence {
  final int id;
  final String node;
  final String mediaType; // image / video
  final String note;
  final String createdAt;

  OverhaulEvidence({
    required this.id,
    required this.node,
    required this.mediaType,
    required this.note,
    required this.createdAt,
  });

  factory OverhaulEvidence.fromJson(Map<String, dynamic> json) {
    return OverhaulEvidence(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      node: json['node']?.toString() ?? '',
      mediaType: json['media_type']?.toString() ?? 'image',
      note: json['note']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  /// 留证图片访问地址（服务端按会话鉴权，需登录后访问）
  String get viewUrl =>
      '${OverhaulConstants.apiEntry}?route=evidence.view&id=$id';

  bool get isVideo => mediaType == 'video';

  String get nodeLabel => OverhaulConstants.evidenceNodeLabel(node);
}

class OverhaulSmsLog {
  final int id;
  final String status;
  final String phoneMask;
  final String content;
  final String sentAt;
  final String createdAt;

  OverhaulSmsLog({
    required this.id,
    required this.status,
    required this.phoneMask,
    required this.content,
    required this.sentAt,
    required this.createdAt,
  });

  factory OverhaulSmsLog.fromJson(Map<String, dynamic> json) {
    return OverhaulSmsLog(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      status: json['status']?.toString() ?? '',
      phoneMask: json['phone_mask']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      sentAt: json['sent_at']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  String get statusLabel => OverhaulConstants.smsStatusLabel(status);
}
