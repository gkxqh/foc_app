import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NavTabItem {
  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool isRequired; // 至少保留首页和我的
  final bool requiresTechnician; // 是否仅技术员可见
  bool isVisible;

  NavTabItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.isRequired = false,
    this.requiresTechnician = false,
    this.isVisible = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isVisible': isVisible,
      };
}

class NavigationProvider extends ChangeNotifier {
  // v3：新增「大修」Tab 并将「活动」默认隐藏（2026-11 大修模块集成）
  static const String _storageKey = 'custom_nav_tabs_config_v3';

  late List<NavTabItem> _items;

  NavigationProvider() {
    _items = _createDefaultItems();
  }

  /// 供编辑界面展示的菜单项（非技术员自动过滤接单广场）
  List<NavTabItem> getItems(bool isTechnician) {
    return _items.where((i) => !i.requiresTechnician || isTechnician).toList();
  }

  /// 供主骨架渲染的可见菜单项（保持设定顺序，非技术员自动过滤接单广场）
  List<NavTabItem> getVisibleItems(bool isTechnician) {
    return _items
        .where((i) => i.isVisible && (!i.requiresTechnician || isTechnician))
        .toList();
  }

  /// 默认顺序：首页 -> 接单广场 -> 大修 -> 工具箱 -> 活动(隐藏) -> 我的
  /// 「大修」默认占用原「活动」位置；「活动」改为默认隐藏，
  /// 底栏设置页可随时调整两者的开关与顺序。
  static List<NavTabItem> _createDefaultItems() {
    return [
      NavTabItem(
        id: 'home',
        label: '首页',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        isRequired: true,
        isVisible: true,
      ),
      NavTabItem(
        id: 'plaza',
        label: '接单广场',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
        isRequired: false,
        requiresTechnician: true,
        isVisible: true,
      ),
      NavTabItem(
        id: 'overhaul',
        label: '大修',
        icon: Icons.build_circle_outlined,
        selectedIcon: Icons.build_circle_rounded,
        isRequired: false,
        isVisible: true,
      ),
      NavTabItem(
        id: 'toolbox',
        label: '工具箱',
        icon: Icons.handyman_outlined,
        selectedIcon: Icons.handyman_rounded,
        isRequired: false,
        isVisible: true,
      ),
      NavTabItem(
        id: 'activity',
        label: '活动',
        icon: Icons.local_activity_outlined,
        selectedIcon: Icons.local_activity_rounded,
        isRequired: false,
        isVisible: false,
      ),
      NavTabItem(
        id: 'profile',
        label: '我的',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        isRequired: true,
        isVisible: true,
      ),
    ];
  }

  /// 从本地加载持久化设置
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;

      final List<dynamic> decoded = jsonDecode(raw);
      final defaultItems = _createDefaultItems();
      final Map<String, NavTabItem> defaultMap = {
        for (var item in defaultItems) item.id: item
      };

      final List<NavTabItem> loaded = [];

      for (var entry in decoded) {
        if (entry is Map<String, dynamic>) {
          final id = entry['id']?.toString();
          final isVisible = entry['isVisible'] == true;
          if (id != null && defaultMap.containsKey(id)) {
            final item = defaultMap.remove(id)!;
            item.isVisible = item.isRequired ? true : isVisible;
            loaded.add(item);
          }
        }
      }

      // 如果有新版本新增的未收录项，追加进去
      if (defaultMap.isNotEmpty) {
        loaded.addAll(defaultMap.values);
      }

      _items = loaded;
      notifyListeners();
    } catch (_) {
      _items = _createDefaultItems();
    }
  }

  /// 调整顺序
  Future<void> reorder(int oldIndex, int newIndex, bool isTechnician) async {
    final currentList = getItems(isTechnician);
    if (oldIndex < 0 ||
        oldIndex >= currentList.length ||
        newIndex < 0 ||
        newIndex > currentList.length) {
      return;
    }

    if (oldIndex < newIndex) {
      newIndex -= 1;
    }

    final item = currentList[oldIndex];
    _items.remove(item);

    // 计算在全量 _items 中的新插入位置
    if (newIndex >= currentList.length - 1) {
      _items.add(item);
    } else {
      final targetItem = currentList[newIndex];
      final targetIndex = _items.indexOf(targetItem);
      _items.insert(targetIndex, item);
    }

    notifyListeners();
    await _save();
  }

  /// 切换显示/隐藏状态
  Future<bool> toggleVisibility(String id, bool visible) async {
    final index = _items.indexWhere((i) => i.id == id);
    if (index == -1) return false;

    final item = _items[index];
    // 核心页面（首页、我的）绝对不允许隐藏
    if (item.isRequired && !visible) {
      return false;
    }

    item.isVisible = visible;
    notifyListeners();
    await _save();
    return true;
  }

  /// 恢复默认菜单设置
  Future<void> resetToDefault() async {
    _items = _createDefaultItems();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _items.map((e) => e.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(list));
    } catch (_) {}
  }
}
