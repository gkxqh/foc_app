import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/providers/navigation_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NavigationProvider Tests', () {
    late NavigationProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = NavigationProvider();
    });

    test('技术员状态下默认包含 6 个 Tab 且顺序为首页、接单广场、大修、工具箱、活动、我的', () {
      final items = provider.getItems(true);
      expect(items.length, 6);
      expect(items.map((e) => e.id), [
        'home',
        'plaza',
        'overhaul',
        'toolbox',
        'activity',
        'profile',
      ]);

      // 「活动」在 v3 默认隐藏（大修 Tab 占用其原位置），可见项为 5 个
      final visible = provider.getVisibleItems(true);
      expect(visible.length, 5);
      expect(visible.map((e) => e.id), [
        'home',
        'plaza',
        'overhaul',
        'toolbox',
        'profile',
      ]);
    });

    test('非技术员状态下自动过滤接单广场，仅展示 5 个 Tab', () {
      final items = provider.getItems(false);
      expect(items.length, 5);
      expect(items.any((e) => e.id == 'plaza'), isFalse);
      expect(items.map((e) => e.id), [
        'home',
        'overhaul',
        'toolbox',
        'activity',
        'profile',
      ]);

      final visible = provider.getVisibleItems(false);
      expect(visible.length, 4);
      expect(visible.any((e) => e.id == 'plaza'), isFalse);
    });

    test('至少保留首页和我的：尝试隐藏必选项被拦截', () async {
      // 尝试隐藏首页
      final homeResult = await provider.toggleVisibility('home', false);
      expect(homeResult, isFalse);

      // 尝试隐藏我的
      final profileResult = await provider.toggleVisibility('profile', false);
      expect(profileResult, isFalse);
    });

    test('可隐藏非核心项（含默认隐藏的大修/活动），visibleItems 立即同步过滤', () async {
      // 隐藏工具箱
      final toolboxResult = await provider.toggleVisibility('toolbox', false);
      expect(toolboxResult, isTrue);
      expect(provider.getVisibleItems(true).any((i) => i.id == 'toolbox'), isFalse);

      // 大修 Tab 默认可见，可隐藏也可重新开启
      final overhaulResult = await provider.toggleVisibility('overhaul', false);
      expect(overhaulResult, isTrue);
      expect(provider.getVisibleItems(true).any((i) => i.id == 'overhaul'), isFalse);

      // 活动 Tab 默认已隐藏，重新开启后出现在底栏
      final activityResult = await provider.toggleVisibility('activity', true);
      expect(activityResult, isTrue);
      expect(provider.getVisibleItems(true).any((i) => i.id == 'activity'), isTrue);
    });

    test('支持重新排序并保持状态', () async {
      // 在技术员视角下，将大修 Tab（index 2）移动到最前
      await provider.reorder(2, 0, true);
      final items = provider.getItems(true);
      expect(items.first.id, 'overhaul');
    });

    test('恢复默认设置能够还原顺序与可见性（活动回到隐藏态）', () async {
      await provider.toggleVisibility('activity', true);
      await provider.reorder(1, 0, true);

      await provider.resetToDefault();
      final items = provider.getItems(true);
      expect(items.length, 6);
      expect(items.map((e) => e.id), [
        'home',
        'plaza',
        'overhaul',
        'toolbox',
        'activity',
        'profile',
      ]);
      expect(
        items.firstWhere((e) => e.id == 'activity').isVisible,
        isFalse,
      );
    });

    test('v3 存储键升级：旧 key 数据不读取，统一落到新版默认（大修显示、活动隐藏）', () async {
      // v2 时代的旧存档留在旧 key 下，新版本不读取（升级后一次性落到新版默认）
      SharedPreferences.setMockInitialValues({
        'custom_nav_tabs_config_v2': [
          {'id': 'home', 'isVisible': true},
          {'id': 'plaza', 'isVisible': true},
          {'id': 'toolbox', 'isVisible': true},
          {'id': 'activity', 'isVisible': true},
          {'id': 'profile', 'isVisible': true},
        ],
      });
      final migrated = NavigationProvider();
      await migrated.load();
      final visible = migrated.getVisibleItems(true);
      // 新默认：大修显示、活动隐藏
      expect(visible.any((e) => e.id == 'overhaul'), isTrue);
      expect(visible.any((e) => e.id == 'activity'), isFalse);
    });
  });
}
