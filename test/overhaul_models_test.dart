import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/models/overhaul/overhaul_directory.dart';
import 'package:foc_app/models/overhaul/overhaul_order.dart';
import 'package:foc_app/models/overhaul/overhaul_models.dart';

void main() {
  group('OverhaulOrder.fromJson', () {
    test('完整字段解析', () {
      final order = OverhaulOrder.fromJson({
        'id': 42,
        'order_no': '0037',
        'station_no': '1',
        'status': 'repairing',
        'customer_name': '张三',
        'customer_phone': '13800000000',
        'customer_phone_mask': '138****0000',
        'backup_phone': '13911111111',
        'customer_qq': '123456',
        'gender': '男',
        'college': '计算机学院',
        'dormitory': 'X园3栋',
        'student_id': '2021123456',
        'device_type': '笔记本',
        'device_model': '联想拯救者',
        'accessories': '电源线',
        'existing_damage': '无',
        'confirmed_out_of_warranty': 1,
        'service_types': '["清灰","系统优化"]',
        'allow_reinstall': '是',
        'allow_format': '否',
        'important_data': '无',
        'problem_description': '电脑很卡',
        'repair_notes': '尽量清灰',
        'notes': '',
        'boot_password': '1234',
        'activity_name': '2026.11-江安大修',
        'activity_date': '2026.11.15',
        'activity_location': '江安校区',
        'technician_id': 7,
        'technician_name': '李四',
        'sms_sent': 1,
        'evidence_counts': {
          'pre_repair': {'total': 2},
          'post_repair': {'total': 5},
        },
        'created_at': '2026-11-15 09:00:00',
        'updated_at': '2026-11-15 10:30:00',
      });

      expect(order.id, 42);
      expect(order.orderNo, '0037');
      expect(order.status, 'repairing');
      expect(order.isRepairing, isTrue);
      expect(order.isActive, isTrue);
      expect(order.isOutOfWarranty, isTrue);
      expect(order.serviceTypes, ['清灰', '系统优化']);
      expect(order.evidenceCount('pre_repair'), 2);
      expect(order.evidenceCount('post_repair'), 5);
      expect(order.evidenceCount('intake'), 0);
      expect(order.smsSent, isTrue);
      expect(order.ownerLine, '张三 13800000000');
      expect(order.deviceLine, '笔记本 联想拯救者');
      expect(
        order.activityLine,
        '2026.11-江安大修 · 2026.11.15 · 江安校区',
      );
    });

    test('字段缺失时防御式兜底', () {
      final order = OverhaulOrder.fromJson(const {});
      expect(order.id, 0);
      expect(order.orderNo, '');
      expect(order.status, '');
      expect(order.isActive, isFalse);
      expect(order.serviceTypes, isEmpty);
      expect(order.evidenceCounts, isEmpty);
      expect(order.isOutOfWarranty, isFalse);
      expect(order.ownerLine, ''); // 姓名与电话均为空时 trim 后为空串
    });

    test('service_types 兼容三种形态', () {
      // JSON 数组字符串（服务端实际形态）
      expect(
        OverhaulOrder.parseServiceTypes('["拆机清洁","数据恢复"]'),
        ['拆机清洁', '数据恢复'],
      );
      // 已是数组
      expect(
        OverhaulOrder.parseServiceTypes(['清灰']),
        ['清灰'],
      );
      // 逗号分隔
      expect(
        OverhaulOrder.parseServiceTypes('清灰, 换硅脂'),
        ['清灰', '换硅脂'],
      );
      // 空值
      expect(OverhaulOrder.parseServiceTypes(null), isEmpty);
      expect(OverhaulOrder.parseServiceTypes(''), isEmpty);
    });

    test('evidence_counts 畸形数据兜底', () {
      expect(OverhaulOrder.parseEvidenceCounts(null), isEmpty);
      expect(
        OverhaulOrder.parseEvidenceCounts({
          'intake': {'total': '3'},
          'broken': 'not-a-map',
          'empty': {},
        }),
        {'intake': 3, 'empty': 0},
      );
    });
  });

  group('OverhaulOrderDetail.fromJson', () {
    test('五类记录解析与空列表兜底', () {
      final detail = OverhaulOrderDetail.fromJson({
        'order': {'id': 1, 'order_no': '0001', 'status': 'completed'},
        'assignments': [
          {
            'id': 1,
            'technician_name': '李四',
            'status': 'transferred',
            'assigned_at': '2026-11-15 09:10',
            'notes': '',
          },
        ],
        'repair_records': [
          {
            'id': 2,
            'technician_name': '李四',
            'result': 'fixed',
            'submitted_at': '2026-11-15 10:00',
            'diagnosis': '积灰严重',
            'solution': '清灰换硅脂',
            'notes': '',
            'technician_signature': 'data:image/png;base64,AAAA',
          },
        ],
        'pickup_records': [
          {
            'id': 3,
            'pickup_time': '2026-11-15 11:00',
            'handler_name': '王五',
            'notes': '',
            'customer_signature': 'data:image/png;base64,BBBB',
          },
        ],
        'evidence': [
          {
            'id': 9,
            'node': 'pre_repair',
            'media_type': 'image',
            'note': '',
            'created_at': '2026-11-15 09:05',
          },
        ],
        'sms_logs': [
          {
            'id': 4,
            'status': 'manual_sent',
            'phone_mask': '138****0000',
            'content': '您的电脑已修好',
            'sent_at': '2026-11-15 10:40',
            'created_at': '2026-11-15 10:39',
          },
        ],
      });

      expect(detail.order.orderNo, '0001');
      expect(detail.assignments.first.statusLabel, '已转单');
      expect(detail.repairRecords.first.resultLabel, '已修复');
      expect(detail.pickupRecords.first.handlerName, '王五');
      expect(detail.evidence.first.isVideo, isFalse);
      expect(
        detail.evidence.first.viewUrl,
        contains('route=evidence.view&id=9'),
      );
      expect(detail.smsLogs.first.statusLabel, '已手动发送');
    });

    test('order 缺失时不抛异常', () {
      final detail = OverhaulOrderDetail.fromJson(const {});
      expect(detail.order.id, 0);
      expect(detail.assignments, isEmpty);
      expect(detail.repairRecords, isEmpty);
      expect(detail.pickupRecords, isEmpty);
      expect(detail.evidence, isEmpty);
      expect(detail.smsLogs, isEmpty);
    });
  });

  group('OverhaulDashboard / 统计模型', () {
    test('dashboard 统计与活动行', () {
      final dashboard = OverhaulDashboard.fromJson({
        'stats': {
          'waiting_assignment': 3,
          'assigned': 5,
          'repairing': 2,
          'completed': 10,
        },
        'activity': {
          'name': '2026.11-江安大修',
          'activity_date': '2026.11.15',
          'location': '江安校区',
        },
      });
      expect(dashboard.waitingAssignment, 3);
      expect(dashboard.completed, 10);
      expect(dashboard.hasActivity, isTrue);
      expect(
        dashboard.activityLine,
        '2026.11-江安大修 · 2026.11.15 · 江安校区',
      );
    });

    test('无活动时 activityLine 提示未设置', () {
      final dashboard = OverhaulDashboard.fromJson({
        'stats': <String, dynamic>{},
        'activity': null,
      });
      expect(dashboard.hasActivity, isFalse);
      expect(dashboard.activityLine, '未设置当前活动');
    });

    test('tech stats 行解析', () {
      final stats = OverhaulTechStats.fromJson({
        'rows': [
          {
            'rank': 1,
            'id': 7,
            'nickname': '李四',
            'campus': '江安',
            'phone': '13800000000',
            'order_count': 12,
            'hours': '6.5',
          },
        ],
        'summary': {'technicians': 1, 'orders': 12},
      });
      expect(stats.rows.first.nickname, '李四');
      expect(stats.rows.first.orderCount, 12);
      expect(stats.summaryTechnicians, 1);
    });
  });

  group('活动 / 值班码 / 会话模型', () {
    test('活动锁定与当前标记', () {
      final activity = OverhaulActivity.fromJson({
        'id': 3,
        'name': '2026.11-江安大修',
        'is_current': 1,
        'is_locked': '0',
        'order_count': '15',
      });
      expect(activity.getIsCurrent, isTrue);
      expect(activity.getIsLocked, isFalse);
      expect(activity.orderCount, 15);
    });

    test('值班码禁用标记', () {
      final code = OverhaulShiftCode.fromJson({
        'id': 1,
        'code': 'SHIFT01',
        'disabled': true,
      });
      expect(code.getDisabled, isTrue);
    });

    test('auth.me 会话解析（staff 与 technician 并存）', () {
      final auth = OverhaulAuthState.fromJson({
        'staff': {
          'role': 'duty',
          'role_label': '',
          'display_name': '值班小王',
        },
        'technician': {'id': 7, 'display_name': '李四'},
      });
      expect(auth.staff?.role, 'duty');
      expect(auth.staff?.label, '现场值班'); // role_label 为空时回退角色字典
      expect(auth.technician?.displayName, '李四');
    });

    test('auth.me 全空会话', () {
      final auth = OverhaulAuthState.fromJson(const {});
      expect(auth.staff, isNull);
      expect(auth.technician, isNull);
    });
  });
}
