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

    test('技术员状态下默认包含 5 个 Tab 且顺序为首页、接单广场、工具箱、活动、我的', () {
      final items = provider.getItems(true);
      expect(items.length, 5);
      expect(items.map((e) => e.id), [
        'home',
        'plaza',
        'toolbox',
        'activity',
        'profile',
      ]);

      final visible = provider.getVisibleItems(true);
      expect(visible.length, 5);
    });

    test('非技术员状态下自动过滤接单广场，仅展示 4 个 Tab', () {
      final items = provider.getItems(false);
      expect(items.length, 4);
      expect(items.any((e) => e.id == 'plaza'), isFalse);
      expect(items.map((e) => e.id), ['home', 'toolbox', 'activity', 'profile']);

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

    test('可隐藏非核心项，且 visibleItems 立即同步过滤', () async {
      // 隐藏工具箱
      final toolboxResult = await provider.toggleVisibility('toolbox', false);
      expect(toolboxResult, isTrue);
      expect(provider.getVisibleItems(true).any((i) => i.id == 'toolbox'), isFalse);

      // 隐藏活动
      final activityResult = await provider.toggleVisibility('activity', false);
      expect(activityResult, isTrue);
      expect(provider.getVisibleItems(true).any((i) => i.id == 'activity'), isFalse);
    });

    test('支持重新排序并保持状态', () async {
      // 在技术员视角下，将工具箱移动到最前
      await provider.reorder(2, 0, true);
      final items = provider.getItems(true);
      expect(items.first.id, 'toolbox');
    });

    test('恢复默认设置能够还原顺序与可见性', () async {
      await provider.toggleVisibility('activity', false);
      await provider.reorder(1, 0, true);

      await provider.resetToDefault();
      final items = provider.getItems(true);
      expect(items.length, 5);
      expect(items.map((e) => e.id), [
        'home',
        'plaza',
        'toolbox',
        'activity',
        'profile',
      ]);
    });
  });
}
