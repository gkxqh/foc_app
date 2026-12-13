import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/mascot/mascot.dart';

void main() {
  group('飞扬娘互动配置', () {
    test('所有展示位都有中文标签', () {
      for (final slot in MascotSlot.values) {
        expect(slot.label.trim(), isNotEmpty, reason: '展示位 ${slot.name} 缺少标签');
      }
      expect(MascotSlot.values.length, 9);
    });

    test('四种台词风格都有标签', () {
      expect(MascotTone.values.map((t) => t.label).toSet().length, 4);
    });

    test('静默风格不产生台词', () {
      expect(MascotLines.randomTap(MascotTone.silent), isNull);
      expect(MascotLines.of(MascotScene.empty, tone: MascotTone.silent), '');
    });

    test('点击台词连续两次不重复', () {
      for (final tone in [
        MascotTone.cold,
        MascotTone.lively,
        MascotTone.mixed,
      ]) {
        String? previous;
        for (var i = 0; i < 20; i++) {
          final line = MascotLines.randomTap(tone);
          expect(line, isNotNull);
          if (previous != null) expect(line, isNot(previous));
          previous = line;
        }
      }
    });

    test('每个互动展示位每种风格至少 5 句，且不超长', () {
      for (final slot in MascotSlot.values) {
        if (slot == MascotSlot.techCard) continue;
        for (final tone in [
          MascotTone.cold,
          MascotTone.lively,
          MascotTone.mixed,
        ]) {
          final lines = MascotLines.pageLines(slot, tone);
          expect(
            lines.length,
            greaterThanOrEqualTo(5),
            reason: '${slot.name}/${tone.name} 只有 ${lines.length} 句',
          );
          for (final line in lines) {
            expect(
              line.length,
              lessThanOrEqualTo(12),
              reason: '${slot.name} 的台词过长会折行：$line',
            );
          }
        }
      }
    });

    test('技术员证不弹台词', () {
      for (final tone in [
        MascotTone.cold,
        MascotTone.lively,
        MascotTone.mixed,
        MascotTone.silent,
      ]) {
        expect(
          MascotLines.randomTap(tone, slot: MascotSlot.techCard),
          isNull,
        );
      }
    });

    test('两种人设各有专属图片资产', () {
      expect(
        MascotAssets.pose(MascotPose.cool),
        'assets/mascot/pose/cool_sm.webp',
      );
      expect(
        MascotAssets.pose(MascotPose.lively),
        'assets/mascot/pose/lively_sm.webp',
      );
      expect(MascotAssets.allPaths.length, 16);
    });

    test('不同展示位的台词不同', () {
      expect(
        MascotLines.pageLines(MascotSlot.wiki, MascotTone.cold),
        isNot(MascotLines.pageLines(MascotSlot.toolbox, MascotTone.cold)),
      );
    });

    test('场景台词按风格切换', () {
      expect(
        MascotLines.of(MascotScene.loginWelcome, tone: MascotTone.cold),
        contains('设备'),
      );
      expect(
        MascotLines.of(MascotScene.loginWelcome, tone: MascotTone.lively),
        '欢迎回来！',
      );
    });
  });
}
