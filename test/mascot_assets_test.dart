import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/mascot/mascot.dart';

void main() {
  group('飞扬娘资产清单', () {
    test('清单里的每个路径都存在', () {
      for (final path in MascotAssets.allPaths) {
        expect(File(path).existsSync(), isTrue, reason: '缺少资产 $path');
      }
    });

    test('资产总量不超过 2 MB 硬预算', () {
      final total = MascotAssets.allPaths.fold<int>(
        0,
        (sum, path) => sum + File(path).lengthSync(),
      );
      expect(total, lessThanOrEqualTo(2 * 1024 * 1024),
          reason: '资产合计 ${(total / 1024).toStringAsFixed(1)} KB 超出预算');
    });

    test('asset() 在亮/暗主题下返回不同路径', () {
      expect(MascotAssets.pose(MascotPose.salute),
          'assets/mascot/pose/salute_lg.webp');
      expect(MascotAssets.pose(MascotPose.salute, dark: true),
          'assets/mascot/pose/salute_lg_dark.webp');
      expect(MascotAssets.expr(MascotExpr.normal, dark: true),
          'assets/mascot/expr/normal_sm_dark.webp');
      expect(MascotAssets.figure(MascotFigure.front, dark: true),
          'assets/mascot/figure/front_lg_dark.webp');
    });
  });

  group('台词库', () {
    test('mixed 档在欢迎/成功场景走元气，其余走冷面', () {
      expect(MascotLines.of(MascotScene.loginWelcome), '欢迎回来！');
      expect(MascotLines.of(MascotScene.complete), '搞定啦，记得给个好评！');
      expect(MascotLines.of(MascotScene.submitFailed), '没提交上，再来一次。');
    });

    test('显式指定语气时忽略全局档', () {
      expect(
        MascotLines.of(MascotScene.loginWelcome, tone: MascotTone.cold),
        '回来了。设备还撑得住？',
      );
    });
  });
}
