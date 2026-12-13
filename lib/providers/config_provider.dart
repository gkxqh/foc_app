import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mascot/mascot_config.dart';
import '../models/sys_config_model.dart';
import '../models/tech_stats_model.dart';
import '../services/config_service.dart';

class ConfigProvider extends ChangeNotifier {
  static const _keyShowTechRank = 'pref_show_tech_rank';
  static const _keyShowAnnouncement = 'pref_show_announcement';
  static const _keyShowMascot = 'pref_show_mascot';
  static const _keyMascotTone = 'pref_mascot_tone';
  static String _slotKey(MascotSlot slot) => 'pref_mascot_slot_${slot.name}';

  final ConfigService _configService = ConfigService();

  List<SysConfigItem> _configs = [];
  bool _repairFlag = true;
  String _globalTips = '';
  String _submitTips = '';

  // 技术员榜单
  String _selectedCampusTab = '总榜';
  List<TopTechModel> _topTechList = [];
  bool _isLoadingRank = false;
  int _rankRequestId = 0; // 竞态防护：快速切换 Tab 时只接受最后一次请求的结果
  bool _showTechRank = true; // 首页是否展示技术员英雄榜
  bool _showAnnouncement = true; // 首页是否展示公告栏（仅技术员设置）
  bool _showMascot = true; // 全站是否展示飞扬娘吉祥物
  final Map<MascotSlot, bool> _mascotSlots = {
    for (final slot in MascotSlot.values) slot: true,
  };
  MascotTone _mascotTone = MascotTone.mixed;

  ConfigProvider() {
    _loadLocalPreferences();
  }

  bool get repairFlag => _repairFlag;
  String get globalTips => _globalTips;
  String get submitTips => _submitTips;
  String get selectedCampusTab => _selectedCampusTab;
  List<TopTechModel> get topTechList => _topTechList;
  bool get isLoadingRank => _isLoadingRank;
  bool get showTechRank => _showTechRank;
  bool get showAnnouncement => _showAnnouncement;
  bool get showMascot => _showMascot;
  MascotTone get mascotTone => _mascotTone;

  /// 单个展示位是否可见：总开关关闭时所有分类一起隐藏。
  bool mascotVisible(MascotSlot slot) =>
      _showMascot && (_mascotSlots[slot] ?? true);

  bool mascotSlotEnabled(MascotSlot slot) => _mascotSlots[slot] ?? true;

  Future<void> _loadLocalPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedRank = prefs.getBool(_keyShowTechRank);
      if (savedRank != null) {
        _showTechRank = savedRank;
      }
      final savedAnnounce = prefs.getBool(_keyShowAnnouncement);
      if (savedAnnounce != null) {
        _showAnnouncement = savedAnnounce;
      }
      final savedMascot = prefs.getBool(_keyShowMascot);
      if (savedMascot != null) {
        _showMascot = savedMascot;
      }
      for (final slot in MascotSlot.values) {
        final saved = prefs.getBool(_slotKey(slot));
        if (saved != null) _mascotSlots[slot] = saved;
      }
      final savedTone = prefs.getInt(_keyMascotTone);
      if (savedTone != null && savedTone < MascotTone.values.length) {
        _mascotTone = MascotTone.values[savedTone];
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setShowTechRank(bool value) async {
    if (_showTechRank == value) return;
    _showTechRank = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyShowTechRank, value);
    } catch (_) {}

    if (value && _topTechList.isEmpty) {
      await fetchTopTech();
    }
  }

  Future<void> setShowAnnouncement(bool value) async {
    if (_showAnnouncement == value) return;
    _showAnnouncement = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyShowAnnouncement, value);
    } catch (_) {}
  }

  Future<void> setShowMascot(bool value) async {
    if (_showMascot == value) return;
    _showMascot = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyShowMascot, value);
    } catch (_) {}
  }

  Future<void> setMascotSlot(MascotSlot slot, bool value) async {
    if ((_mascotSlots[slot] ?? true) == value) return;
    _mascotSlots[slot] = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_slotKey(slot), value);
    } catch (_) {}
  }

  Future<void> setMascotTone(MascotTone tone) async {
    if (_mascotTone == tone) return;
    _mascotTone = tone;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyMascotTone, tone.index);
    } catch (_) {}
  }

  Future<void> fetchConfig() async {
    try {
      _configs = await _configService.getConfig();
      for (final item in _configs) {
        if (item.name == 'Global_Flag') {
          _repairFlag = item.data == '1';
        } else if (item.name == 'Global_Tips') {
          _globalTips = item.data;
        } else if (item.name == 'Submit_Tips') {
          _submitTips = item.data;
        }
      }
      notifyListeners();
    } catch (_) {
      // 拉取失败时保留上一次配置（默认报修通道开启），避免开关状态与服务端相反
    }
  }

  Future<void> setCampusTab(String tab) async {
    _selectedCampusTab = tab;
    notifyListeners();
    await fetchTopTech();
  }

  Future<void> fetchTopTech() async {
    final requestId = ++_rankRequestId;
    _isLoadingRank = true;
    notifyListeners();
    try {
      final list = await _configService.getTopTech(
        campus: _selectedCampusTab,
        monthly: _selectedCampusTab == '月榜',
      );
      if (requestId != _rankRequestId) return; // 已有更新的请求，丢弃过期结果
      _topTechList = list;
    } catch (_) {
      if (requestId != _rankRequestId) return;
      _topTechList = [];
    }
    _isLoadingRank = false;
    notifyListeners();
  }
}
