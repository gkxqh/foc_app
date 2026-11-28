import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/core/constants/overhaul_constants.dart';

void main() {
  group('OverhaulConstants claim token 提取', () {
    test('纯领取码（16-64 位字母数字）直接返回', () {
      expect(
        OverhaulConstants.extractClaimToken('AbCdEf1234567890'),
        'AbCdEf1234567890',
      );
      expect(
        OverhaulConstants.extractClaimToken(
          'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8',
        ),
        'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8',
      );
    });

    test('过短或含非法字符的纯文本返回 null', () {
      expect(OverhaulConstants.extractClaimToken('short123'), isNull);
      expect(
        OverhaulConstants.extractClaimToken('这不是一个领取码'),
        isNull,
      );
      expect(OverhaulConstants.extractClaimToken(''), isNull);
    });

    test('普通 URL query 中的 claim 参数', () {
      expect(
        OverhaulConstants.extractClaimToken(
          'https://focapp.feiyang.ac.cn/public/newrepair/index.html?claim=AbCdEf1234567890',
        ),
        'AbCdEf1234567890',
      );
    });

    test('hash 路由 URL 中的 claim 参数（大修网页端实际形态）', () {
      expect(
        OverhaulConstants.extractClaimToken(
          'https://focapp.feiyang.ac.cn/public/newrepair/index.html#/tech?claim=AbCdEf1234567890',
        ),
        'AbCdEf1234567890',
      );
    });

    test('无 claim 参数的 URL 返回 null', () {
      expect(
        OverhaulConstants.extractClaimToken(
          'https://focapp.feiyang.ac.cn/public/newrepair/index.html#/tech',
        ),
        isNull,
      );
    });

    test('前后空白字符被忽略', () {
      expect(
        OverhaulConstants.extractClaimToken('  AbCdEf1234567890\n'),
        'AbCdEf1234567890',
      );
    });
  });

  group('OverhaulConstants 标签字典', () {
    test('状态标签完整覆盖状态机', () {
      expect(
        OverhaulConstants.statusLabel('waiting_assignment'),
        '待技术员接机',
      );
      expect(OverhaulConstants.statusLabel('assigned'), '已分配');
      expect(OverhaulConstants.statusLabel('repairing'), '维修中');
      expect(OverhaulConstants.statusLabel('ready_for_pickup'), '待通知');
      expect(OverhaulConstants.statusLabel('notified'), '待取机');
      expect(OverhaulConstants.statusLabel('completed'), '已完成');
      expect(OverhaulConstants.statusLabel('cancelled'), '已取消');
      expect(OverhaulConstants.statusLabel('unknown'), '未知状态');
    });

    test('留证节点标签', () {
      expect(OverhaulConstants.evidenceNodeLabel('intake'), '接机留证');
      expect(OverhaulConstants.evidenceNodeLabel('post_repair'), '维修完成留证');
      expect(OverhaulConstants.evidenceNodeLabel('custom'), 'custom');
    });

    test('工位角色守卫：admin/duty 全开，其余角色受限', () {
      expect(OverhaulConstants.canUseAllStations('admin'), isTrue);
      expect(OverhaulConstants.canUseAllStations('duty'), isTrue);
      expect(OverhaulConstants.canUseAllStations('intake'), isFalse);
      expect(OverhaulConstants.canUseAllStations('dispatcher'), isFalse);
      expect(OverhaulConstants.canUseAllStations(''), isFalse);
    });
  });
}
