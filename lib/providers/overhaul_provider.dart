import 'dart:async';

import 'package:flutter/widgets.dart'
    show AppLifecycleState, ChangeNotifier, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart' show ApiResponse;
import '../models/overhaul/overhaul_directory.dart';
import '../models/overhaul/overhaul_order.dart';
import '../services/overhaul_api_service.dart';

/// 飞扬大修全局状态：三套会话（技术员 / 现场值班 / 管理员共用 staff 态）、
/// 当前活动信息（供首页卡片智能显隐）、技术员工单缓存与轮询。
class OverhaulProvider extends ChangeNotifier {
  final OverhaulApiService _api = OverhaulApiService();

  OverhaulAuthState? _auth;
  bool _restored = false;
  bool _restoring = false;

  // 当前活动（值班/管理员探测，或技术员工单里的活动名）
  String? _currentActivityName;
  bool? _hasCurrentActivity; // null = 尚未探测

  // 大修身份记忆(2026-11-28):'tech' / 'duty' / null。
  // 与活动标识绑定:进入时探测到当前活动已变化则自动失效(下次大修后消失)。
  String? _defaultRole;
  String? _defaultRoleActivity; // 绑定的是活动名(统一口径,见 probe)
  String? _currentActivityKey; // 当前活动名(活动变化失效比对用)
  bool _roleAutoEntryUsed = false; // 冷启动后仅自动进入一次,返回选择页后不再强推
  bool _techBinding = false; // 技术员自动绑定进行中(含弹主 App 登录页前)

  // 技术员工单缓存
  List<OverhaulOrder> _techOrders = [];
  List<OverhaulOrder> _techPool = [];
  DateTime? _lastTechLoad;
  bool _techLoading = false;
  bool _hasNewTechOrder = false;
  Set<String> _seenPoolIds = {};
  Timer? _pollTimer;

  OverhaulAuthState? get auth => _auth;
  bool get restored => _restored;

  // 「已保存的登录状态」(设置页登录管理展示)
  bool get dutySaved => _api.dutySaved;
  bool get adminSaved => _api.adminSaved;
  String? get adminSavedUsername => _api.adminSavedUsername;

  OverhaulStaff? get staff => _auth?.staff;
  OverhaulTechnicianSession? get technician => _auth?.technician;
  bool get isTechnicianLoggedIn => technician != null;
  bool get isStaffLoggedIn => staff != null;
  bool get isAdmin => staff?.role == 'admin';

  String? get currentActivityName => _currentActivityName;
  bool? get hasCurrentActivity => _hasCurrentActivity;

  String? get defaultRole => _defaultRole;
  bool get roleAutoEntryUsed => _roleAutoEntryUsed;
  void markRoleAutoEntryUsed() => _roleAutoEntryUsed = true;

  bool get techBinding => _techBinding;
  void setTechBinding(bool v) {
    if (_techBinding == v) return;
    _techBinding = v;
    notifyListeners();
  }

  /// 自动进入决策(冷启动后首次进入大修 Tab / 打开大修主页时判定一次):
  /// - tech/duty 会话可用 → 直接进对应工作台
  /// - duty 会话失效 → 返回 dutyExpired(按用户确认:留在选择页提示)
  /// - tech 未绑定 → 返回 needTechBind(调用方凭主 App 登录态走自动绑定)
  /// - 无记忆 → 返回 none 并消费标记(本次会话不再判定)
  OverhaulAutoEnter prepareAutoEnter() {
    if (_roleAutoEntryUsed) return OverhaulAutoEnter.none;
    final role = _defaultRole;
    if (role == null) {
      _roleAutoEntryUsed = true;
      return OverhaulAutoEnter.none;
    }
    _roleAutoEntryUsed = true;
    if (role == 'duty') {
      return isStaffLoggedIn
          ? OverhaulAutoEnter.duty
          : OverhaulAutoEnter.dutyExpired;
    }
    return isTechnicianLoggedIn
        ? OverhaulAutoEnter.tech
        : OverhaulAutoEnter.needTechBind;
  }

  /// 记住身份选择并绑定当前活动标识;探测不到活动时留空(不参与失效比对)
  Future<void> setDefaultRole(String role) async {
    _defaultRole = role;
    _defaultRoleActivity = _currentActivityKey;
    _roleAutoEntryUsed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('overhaul_default_role', role);
    if (_defaultRoleActivity == null) {
      await prefs.remove('overhaul_role_activity');
    } else {
      await prefs.setString('overhaul_role_activity', _defaultRoleActivity!);
    }
    notifyListeners();
  }

  /// 进入大修前调用:探测到活动已变化则清除身份记忆(下次大修后消失)。
  /// [currentActivityLine] 供测试注入;默认用最近一次探测结果。
  Future<void> invalidateRoleIfActivityChanged({String? currentActivityLine}) async {
    if (_defaultRole == null) return;
    final current = currentActivityLine ?? _currentActivityKey;
    if (current != null &&
        _defaultRoleActivity != null &&
        current != _defaultRoleActivity) {
      await resetDefaultRole();
    }
  }

  /// 开发者选项:重置大修身份选择
  Future<void> resetDefaultRole() async {
    _defaultRole = null;
    _defaultRoleActivity = null;
    _roleAutoEntryUsed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('overhaul_default_role');
    await prefs.remove('overhaul_role_activity');
    notifyListeners();
  }

  List<OverhaulOrder> get techOrders => _techOrders;
  List<OverhaulOrder> get techPool => _techPool;
  List<OverhaulOrder> get techActiveOrders =>
      _techOrders.where((o) => o.isActive).toList();
  List<OverhaulOrder> get techHistoryOrders =>
      _techOrders.where((o) => !o.isActive).toList();
  bool get techLoading => _techLoading;
  bool get hasNewTechOrder => _hasNewTechOrder;

  /// 启动恢复：有凭据则静默重登并探测当前活动
  Future<void> restoreSession() async {
    if (_restoring || _restored) return;
    _restoring = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _defaultRole = prefs.getString('overhaul_default_role');
      _defaultRoleActivity = prefs.getString('overhaul_role_activity');
      await _api.restoreSession();
      _auth = _api.authState ?? OverhaulAuthState();
      await probeCurrentActivity();
      // 下次大修后身份记忆自动失效:当前活动与记忆不一致即清除
      await invalidateRoleIfActivityChanged();
    } finally {
      _restoring = false;
      _restored = true;
      notifyListeners();
    }
  }

  /// 探测当前活动：优先管理员/值班 dashboard.stats，其次技术员最新工单活动名。
  /// 无凭据时不探测（hasCurrentActivity 保持 null，卡片走常显兜底）。
  Future<void> probeCurrentActivity() async {
    // 优先:值班/管理员会话下 dashboard.stats 顺带返回当前活动与统计
    if (_auth?.staff != null) {
      final res = await _api.dashboardStats();
      if (res.success && res.data != null) {
        _currentActivityKey = res.data!.activityName;
        _applyActivity(res.data!.activityName, res.data!.hasActivity);
        notifyListeners();
        return;
      }
      // 值班探测失败不标记——可能仅是请求失败,走统一兜底重查
    }
    // 统一兜底:activity.current 免认证可查(未登录/技术员/会话失效均可),
    // 确保未登录状态也能显示当前活动(2026-11-28 用户实测纠正)
    final actRes = await _api.activityCurrent(
      kind: _auth?.technician != null
          ? OverhaulSessionKind.technician
          : OverhaulSessionKind.none,
    );
    if (actRes.success) {
      final name = actRes.data?['name']?.toString();
      _currentActivityKey = (name != null && name.isNotEmpty) ? name : null;
      _applyActivity(_currentActivityKey, _currentActivityKey != null);
      notifyListeners();
      return;
    }
    // 探测失败(网络等)保持现状不更新,避免误清身份记忆
  }

  void _applyActivity(String? name, bool has) {
    _currentActivityName = has ? name : null;
    _hasCurrentActivity = has;
  }

  // ===== 技术员会话 =====

  /// 自动绑定技术员身份(主 App token → 大修技术员会话,免口令)
  Future<ApiResponse<dynamic>> technicianAutoLogin() async {
    final res = await _api.autoBindTechnician();
    if (res.success) {
      await refreshAuth();
      await loadTechOrders(force: true);
      await probeCurrentActivity();
    }
    return res;
  }

  /// 主 App 登出或切换账号时由 AuthProvider 调用：技术员位随飞扬账号结束。
  /// 清空缓存的维修单并停掉轮询，避免下一个登录的人看到或操作上一个人的工单；
  /// 值班/管理员会话与账号无关，保持不动
  Future<void> onMainAccountChanged() async {
    _techOrders = const [];
    _techPool = const [];
    stopTechPolling();
    await _api.detachTechnicianSession();
    _auth = _api.authState ?? OverhaulAuthState();
    notifyListeners();
  }

  Future<void> technicianLogout() async {
    await _api.technicianLogout();
    // 后端没有独立的技术员登出端点：必须同时 detach，否则下一次 refreshAuth
    // 又会从仍然有效的会话 cookie 里把技术员认回来
    await _api.detachTechnicianSession();
    _techOrders = const [];
    _techPool = const [];
    stopTechPolling();
    _auth = _api.authState ?? OverhaulAuthState();
    notifyListeners();
  }

  Future<void> refreshAuth() async {
    await _api.refreshAuth();
    _auth = _api.authState ?? OverhaulAuthState();
    notifyListeners();
  }

  // ===== 技术员工单加载与轮询 =====

  Future<bool> loadTechOrders({bool force = false}) async {
    if (_techLoading) return false;
    if (!force &&
        _lastTechLoad != null &&
        DateTime.now().difference(_lastTechLoad!) <
            const Duration(seconds: 3)) {
      return true;
    }
    _techLoading = true;
    notifyListeners();
    try {
      final res = await _api.technicianOrders();
      if (res.success && res.data != null) {
        _techOrders = (res.data!['orders'] as List?)
                ?.whereType<Map>()
                .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [];
        _techPool = (res.data!['pool'] as List?)
                ?.whereType<Map>()
                .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [];
        _lastTechLoad = DateTime.now();
        _detectNewPoolOrders();
        return true;
      }
      return false;
    } finally {
      _techLoading = false;
      notifyListeners();
    }
  }

  /// 新待接单出现时点亮闪烁标志（对齐网页端 flashOnNew）
  void _detectNewPoolOrders() {
    final ids = _techPool.map((o) => o.id.toString()).toSet();
    if (_seenPoolIds.isEmpty) {
      _seenPoolIds = ids;
      return;
    }
    final hasNew = ids.difference(_seenPoolIds).isNotEmpty;
    _seenPoolIds = ids;
    if (hasNew) {
      _hasNewTechOrder = true;
      Timer(const Duration(seconds: 5), () {
        _hasNewTechOrder = false;
        notifyListeners();
      });
    }
  }

  void clearNewOrderFlag() {
    if (_hasNewTechOrder) {
      _hasNewTechOrder = false;
      notifyListeners();
    }
  }

  /// 工作台页面可见期间的 6 秒轮询（与网页端一致；App 退后台时暂停）
  void startTechPolling() {
    stopTechPolling();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      loadTechOrders();
    });
  }

  void stopTechPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// 刷新会话（登录态变化后统一入口）
  Future<void> syncAuthAndActivity() async {
    await refreshAuth();
    await probeCurrentActivity();
  }

  // ===== staff 会话 =====

  Future<ApiResponse<dynamic>> staffShiftLogin(
    String code, {
    bool persist = true,
  }) async {
    final res = await _api.staffShiftLogin(code, persist: persist);
    if (res.success) await syncAuthAndActivity();
    return res;
  }

  Future<ApiResponse<dynamic>> staffAdminLogin(
    String username,
    String password, {
    bool persist = true,
  }) async {
    final res = await _api.staffAdminLogin(username, password, persist: persist);
    if (res.success) await syncAuthAndActivity();
    return res;
  }

  Future<ApiResponse<dynamic>> staffLogout() async {
    final res = await _api.staffLogout();
    if (res.success) {
      await refreshAuth();
      await probeCurrentActivity();
    }
    return res;
  }

  // ===== 登录状态管理（设置页入口） =====

  /// 删除值班码保存状态；若当前正是值班会话（非管理员）则一并退出
  Future<void> clearDutyLoginState() async {
    await _api.clearShiftCodeSave();
    final role = staff?.role;
    if (role != null && role != 'admin') {
      await staffLogout();
    } else {
      notifyListeners();
    }
  }

  /// 删除管理员保存状态；若当前正是管理员会话则一并退出
  Future<void> clearAdminLoginState() async {
    await _api.clearAdminSave();
    if (isAdmin) {
      await staffLogout();
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopTechPolling();
    super.dispose();
  }
}


/// 大修身份自动进入的决策结果
enum OverhaulAutoEnter { none, tech, duty, dutyExpired, needTechBind }
