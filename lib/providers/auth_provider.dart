import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart';
import '../models/saved_account.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/oidc_service.dart';
import '../services/passkey_service.dart';
import '../services/widget_snapshot_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();
  final ApiClient _client = ApiClient();

  static const _kRememberEnabled = 'remember_enabled';
  static const _kSavedAccounts = 'saved_accounts';

  UserModel? _user;
  bool _isLoading = false;
  bool _isLoggedIn = false;

  // 验证码倒计时
  int _countdown = 0;
  Timer? _timer;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _isLoggedIn;
  int get countdown => _countdown;
  bool get isCountingDown => _countdown > 0;
  bool get isTechnician => _user?.isTechnician ?? false;

  /// 当前登录 token（账号中心原生接口的 Bearer 凭据；null 未登录）
  String? get authToken => _client.accessToken;

  /// token 是否已是飞扬账号 IdP JWT。旧版手机号登录是 legacy token：
  /// 调账号中心接口会 401，「我的」据此显示升级提示。
  bool get isJwtAccount => _client.isJwtToken;

  /// 仅测试使用：直接注入用户状态
  @visibleForTesting
  void setUserForTest(UserModel? user) {
    _user = user;
    _isLoggedIn = user != null;
    notifyListeners();
  }

  /// 仅测试使用：模拟已登录的飞扬 JWT 会话（不读写 SharedPreferences / 不发网）。
  @visibleForTesting
  void setJwtSessionForTest({
    String accessToken = 'test-access-token',
    String refreshToken = 'test-refresh-token',
  }) {
    _client.debugSetSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenKind: 'jwt',
    );
    _isLoggedIn = true;
    notifyListeners();
  }

  /// 仅测试使用：模拟旧版 30 天 token 会话（未升级飞扬账号）。
  @visibleForTesting
  void setLegacySessionForTest({String accessToken = 'legacy-test-token'}) {
    _client.debugSetSession(
      accessToken: accessToken,
      refreshToken: null,
      tokenKind: 'legacy',
    );
    _isLoggedIn = true;
    notifyListeners();
  }

  /// 使用中登录态确定失效（legacy 401，或 JWT 续期被 IdP 拒绝）时触发，
  /// 用于展示"登录已过期"全局提示。登录页切换账号等未登录场景不触发。
  Function()? onSessionExpiredHint;

  /// 主账号会话结束或更换（登出、切换到别的账号、换了账号重新登录）时触发。
  /// 与飞扬账号绑定的子会话（如大修的技术员会话）必须随之失效，
  /// 否则下一个登录的人会沿用它进入上一个人的工作台
  Future<void> Function()? onMainAccountChanged;

  AuthProvider() {
    _client.onUnauthorized = () {
      // 并发的多个 401 会各触发一次：先把登录态置为 false，保证只登出、只提示一次
      if (!_isLoggedIn) return;
      _isLoggedIn = false;
      unawaited(logout());
      onSessionExpiredHint?.call();
    };
    _client.onSessionRotated = _onSessionRotated;
  }

  /// JWT 每次续期都会轮换 refresh，本机保存的账号里存的还是旧值。不跟着更新的话，
  /// 下次切换该账号用的就是已作废的 refresh——按 IdP 的防重放策略，整族令牌都会被吊销
  void _onSessionRotated(String accessToken, String refreshToken) {
    unawaited(_syncSavedAccountTokens(accessToken, refreshToken));
  }

  Future<void> _syncSavedAccountTokens(
    String accessToken,
    String refreshToken,
  ) async {
    final phone = _user?.phone;
    if (phone == null || phone.isEmpty) return;
    final list = await loadSavedAccounts();
    var changed = false;
    final updated = list.map((a) {
      if (a.phone != phone || a.tokenKind != 'jwt') return a;
      changed = true;
      return SavedAccount(
        phone: a.phone,
        token: accessToken,
        refreshToken: refreshToken,
        tokenKind: 'jwt',
        nickname: a.nickname,
        avatarUrl: a.avatarUrl,
        role: a.role,
        savedAt: a.savedAt,
      );
    }).toList();
    if (changed) await _persistSavedAccounts(updated);
  }

  /// 账号中心等直接读令牌的调用方使用：让 JWT 会话先续期，拿到未过期的 access。
  /// 返回 false 表示暂时无法续期（登录态保留）或本就是 legacy 令牌
  Future<bool> refreshAccessToken() async {
    final outcome = await _client.refreshSessionDetailed();
    if (outcome == RefreshOutcome.rejected) {
      // 续期被 IdP 拒绝：与业务请求撞上 401 时同样处理——登出并提示
      _client.onUnauthorized?.call();
    }
    return outcome == RefreshOutcome.rotated;
  }

  Future<void> _saveUserToCache(UserModel user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_user_info', jsonEncode(user.toJson()));
    } catch (_) {}
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    await _client.init();
    final prefs = await SharedPreferences.getInstance();

    // 优先读取本地持久化缓存的用户信息，实现秒开与状态保持。
    // 登录态必须同时持有 token：仅有缓存而无 token 时视为未登录，避免缓存独立造成假登录。
    final hasToken =
        _client.accessToken != null && _client.accessToken!.isNotEmpty;
    try {
      final cachedJson = prefs.getString('cached_user_info');
      if (cachedJson != null && cachedJson.isNotEmpty) {
        _user = UserModel.fromJson(jsonDecode(cachedJson));
        _isLoggedIn = hasToken;
        if (!hasToken) {
          await prefs.remove('cached_user_info');
          _user = null;
        }
      }
    } catch (_) {}

    // 如果已持有 token，静默向服务端同步最新用户信息
    if (hasToken) {
      try {
        final userInfo = await _authService.getUserInfo();
        if (userInfo != null) {
          _user = userInfo;
          _isLoggedIn = true;
          await _saveUserToCache(userInfo);
        }
      } catch (_) {}
    }

    _isLoading = false;
    notifyListeners();
    // 登录态/用户信息同步到桌面小组件；快照管线内部吞掉异常
    unawaited(WidgetSnapshotService.refreshUser());
  }

  // ============ 本机保存账号（QQ 式快速切换） ============

  /// 读取本机保存的全部账号
  Future<List<SavedAccount>> loadSavedAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_kSavedAccounts) ?? [];
      return raw.map((s) => SavedAccount.fromJson(jsonDecode(s))).toList()
        ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    } catch (_) {
      return [];
    }
  }

  Future<void> _persistSavedAccounts(List<SavedAccount> accounts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kSavedAccounts,
      accounts.map((a) => jsonEncode(a.toJson())).toList(),
    );
  }

  /// 登录成功后保存/更新账号（同手机号覆盖）
  Future<void> upsertSavedAccount(SavedAccount account) async {
    final list = await loadSavedAccounts();
    list.removeWhere((a) => a.phone == account.phone);
    list.add(account);
    await _persistSavedAccounts(list);
  }

  Future<void> removeSavedAccount(String phone) async {
    final list = await loadSavedAccounts();
    list.removeWhere((a) => a.phone == phone);
    await _persistSavedAccounts(list);
  }

  Future<void> clearSavedAccounts() async {
    await _persistSavedAccounts([]);
  }

  /// 切换到已保存的账号：静默验证其 token，有效则直接恢复登录态。
  /// fyauth（jwt）账号的 access 仅 15 分钟有效——先凭保存的轮换 refresh 续期再验证。
  /// 返回 null 表示成功；否则返回错误文案。
  /// - 登录确定失效（续期被 IdP 拒绝 / 资料接口回 401）：移除该保存账号；
  /// - 网络瞬时异常：保留该账号，并把切换前的登录态原样恢复，不清任何令牌。
  Future<String?> switchToSavedAccount(SavedAccount account) async {
    // 已是该账号：当前会话就是活的，不必（也不能）拿保存的旧 refresh 去续期
    if (_isLoggedIn &&
        account.phone.isNotEmpty &&
        account.phone == _user?.phone) {
      await refreshUserInfo();
      return null;
    }

    // 记住切换前的会话：任何失败都要能原样恢复，不能把当前登录态一起弄丢
    final previousAccess = _client.accessToken;
    final previousRefresh = _client.refreshToken;
    final previousKind = _client.tokenKind;

    Future<void> restorePrevious() async {
      if (previousAccess == null || previousAccess.isEmpty) {
        await _client.clearToken();
      } else if (previousKind == 'jwt' && previousRefresh != null) {
        await _client.setAuthSession(
          accessToken: previousAccess,
          refreshToken: previousRefresh,
        );
      } else {
        await _client.setToken(previousAccess);
      }
    }

    final isJwtAccount =
        account.tokenKind == 'jwt' && account.refreshToken.isNotEmpty;
    if (isJwtAccount) {
      await _client.setAuthSession(
        accessToken: account.token,
        refreshToken: account.refreshToken,
      );
      final outcome = await _client.refreshSessionDetailed();
      if (outcome != RefreshOutcome.rotated) {
        await restorePrevious();
        // rejected 时令牌已在续期流程里清空；当前登录态必须恢复回来
        if (outcome == RefreshOutcome.rejected) {
          await removeSavedAccount(account.phone);
          return '该账号登录已过期，请重新登录';
        }
        return '网络异常，请检查网络后重试';
      }
    } else {
      await _client.setToken(account.token);
    }
    final (userInfo, isAuthError) = await _authService.getUserInfoDetailed();
    if (userInfo == null) {
      await restorePrevious();
      if (isAuthError) {
        // token 已过期/账号已注销：移除该保存账号
        await removeSavedAccount(account.phone);
        return '该账号登录已过期，请重新登录';
      }
      // 网络异常：该账号仍保留在列表中，可稍后重试
      return '网络异常，请检查网络后重试';
    }
    _user = userInfo;
    _isLoggedIn = true;
    await _saveUserToCache(userInfo);
    // 刷新账号快照（昵称/头像可能变更；jwt 账号的 token/refresh 已随续期轮换，一并更新）
    await upsertSavedAccount(
      SavedAccount(
        phone: account.phone,
        token: _client.accessToken ?? account.token,
        refreshToken: _client.refreshToken ?? account.refreshToken,
        tokenKind: _client.tokenKind,
        nickname: userInfo.nickname,
        avatarUrl: userInfo.avatarUrl,
        role: userInfo.role,
        savedAt: account.savedAt,
      ),
    );
    notifyListeners();
    // 切换账号后旧工单不再属于当前用户，丢弃快照中的工单数据
    unawaited(WidgetSnapshotService.refreshUser(resetTickets: true));
    // 上一个账号的子会话（大修技术员位）必须失效
    unawaited(onMainAccountChanged?.call());
    return null;
  }

  // 发送手机验证码（App 端走 phonesend 免鉴权接口，带 60s/小时频控）
  Future<ApiResponse<Map<String, dynamic>>> sendSmsCode(String phone) async {
    final res = await _authService.sendLoginCode(phone);
    if (res.success) {
      startCountdown();
    }
    return res;
  }

  // 发送注册验证码（App 端走 phoneregsend 免鉴权接口，带 60s/小时频控）
  Future<ApiResponse<Map<String, dynamic>>> sendRegisterSmsCode(
    String phone,
  ) async {
    final res = await _authService.sendRegisterSms(phone);
    if (res.success) {
      startCountdown();
    }
    return res;
  }

  void startCountdown() {
    _countdown = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 0) {
        _countdown--;
        notifyListeners();
      } else {
        _timer?.cancel();
      }
    });
    notifyListeners();
  }

  // 验证码登录 / 校验（App 端走 phonelogin 30 天 token；迁移分支保留旧接口）
  Future<bool> verifyAndLogin(
    String phone,
    String code, {
    bool isMigration = false,
  }) async {
    _isLoading = true;
    notifyListeners();

    ApiResponse<Map<String, dynamic>> res;
    if (isMigration) {
      res = await _authService.userMigration(phone, code);
    } else {
      res = await _authService.loginWithCode(phone, code);
    }

    if (res.success) {
      await _finishLogin(phone);
    }

    _isLoading = false;
    notifyListeners();
    return res.success;
  }

  // 手机号注册（App 端走 phoneregister 30 天 token，注册即登录）。
  // 返回原始响应：调用方据 raw['status'] 区分 already_registered 等服务端分支。
  Future<ApiResponse<Map<String, dynamic>>> registerAndLogin(
    String phone,
    String code,
  ) async {
    _isLoading = true;
    notifyListeners();

    final res = await _authService.registerWithCode(phone, code);
    if (res.success) {
      await _finishLogin(phone);
    }

    _isLoading = false;
    notifyListeners();
    return res;
  }

  /// 扫码登录：出码方轮询拿到 token（QrLoginService 已写入 ApiClient）后的收尾，
  /// 手机号以服务端资料为准
  Future<void> completeQrLogin() async {
    _isLoading = true;
    notifyListeners();
    await _finishLogin(null);
    _isLoading = false;
    notifyListeners();
  }

  /// App 内直连发送 IdP 验证码（channel: phone | email），不跳浏览器。
  /// 返回可直接展示的错误文案，null 表示发送成功。
  Future<String?> sendFyDirectCode({
    required String channel,
    required String account,
  }) async {
    try {
      if (channel == 'email') {
        await OidcService.sendEmailCode(account);
      } else {
        await OidcService.sendSmsCode(account);
      }
      startCountdown();
      return null;
    } on OidcException catch (e) {
      return e.message;
    } catch (e) {
      return '验证码发送失败，请检查网络后重试';
    }
  }

  /// App 内直连登录（不跳网页）：手机号/邮箱 + 验证码经 IdP fy_sms / fy_email
  /// 直接签发与授权码登录同一套 JWT（15 分钟）+ 轮换 refresh（30 天）。
  Future<String?> loginWithFyDirect({
    required String channel,
    required String account,
    required String code,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final pair = channel == 'email'
          ? await OidcService.exchangeEmail(email: account, code: code)
          : await OidcService.exchangeSms(phone: account, code: code);
      await _client.setAuthSession(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      await _finishLogin(null);
      return null;
    } on OidcException catch (e) {
      return e.message;
    } catch (e) {
      final brief = e.toString().replaceAll(RegExp(r'\s+'), ' ');
      return brief.length > 100
          ? '登录失败：${brief.substring(0, 100)}…'
          : '登录失败：$brief';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 统一飞扬账号扫码登录（App 内出码页轮询到 confirmed 后调用）：
  /// 凭 poll_token 换与直连登录同一套 JWT + 轮换 refresh，返回错误文案或 null。
  Future<String?> loginWithFyQr({required String pollToken}) async {
    try {
      final pair = await OidcService.exchangeQr(pollToken: pollToken);
      await _client.setAuthSession(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      await _finishLogin(null);
      return null;
    } on OidcException catch (e) {
      return e.message;
    } catch (e) {
      final brief = e.toString().replaceAll(RegExp(r'\s+'), ' ');
      return brief.length > 100
          ? '登录失败：${brief.substring(0, 100)}…'
          : '登录失败：$brief';
    }
  }

  /// 统一身份认证登录（P3）：跳系统浏览器完成四通道登录（通行密钥/扫码/邮箱/手机号，
  /// 未注册手机号自动建号），回调授权码换 IdP JWT（15 分钟）+ 轮换 refresh（30 天）。
  /// 返回 null 表示成功；否则返回可直接展示的错误文案（含用户取消）。
  Future<String?> loginWithFyAuth() async {
    _isLoading = true;
    notifyListeners();
    try {
      final pair = await OidcService.login();
      await _client.setAuthSession(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      await _finishLogin(null);
      return null;
    } on OidcException catch (e) {
      return e.message;
    } catch (e) {
      // 未知异常也带详情：统一认证是新链路，报错必须可排查
      final brief = e.toString().replaceAll(RegExp(r'\s+'), ' ');
      return brief.length > 100
          ? '登录失败：${brief.substring(0, 100)}…'
          : '登录失败：$brief';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 应用内通行密钥直连登录（Android）：本机 Credential Manager 完成断言，
  /// token 端点 fy_passkey grant 换令牌，不跳浏览器。取消返回 null 文案由页面静默。
  Future<String?> loginWithPasskey() async {
    _isLoading = true;
    notifyListeners();
    try {
      final pair = await PasskeyService.instance.login();
      await _client.setAuthSession(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      await _finishLogin(null);
      return null;
    } on OidcException catch (e) {
      return e.message;
    } on PasskeyCancelledException {
      return '已取消登录';
    } on PasskeyFlowException catch (e) {
      return e.message;
    } catch (e) {
      final brief = e.toString().replaceAll(RegExp(r'\s+'), ' ');
      return brief.length > 100
          ? '登录失败：${brief.substring(0, 100)}…'
          : '登录失败：$brief';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // 登录/注册成功后的公共收尾：拉取资料、落缓存、按需保存账号、刷新小组件。
  // phone 为 null（扫码登录）时以拉取到的资料手机号为准
  Future<void> _finishLogin(String? phone) async {
    final previousPhone = _isLoggedIn ? _user?.phone : null;
    final userInfo = await _authService.getUserInfo();
    // 拉资料时令牌被服务端拒绝（已清除并触发登出）：不能进入"有资料、无令牌"的假登录态
    if (_client.accessToken == null || _client.accessToken!.isEmpty) {
      _isLoggedIn = false;
      _user = null;
      return;
    }
    _user = userInfo ?? UserModel(phone: phone ?? '');
    _isLoggedIn = true;
    // 换了账号：上一个账号的子会话（大修技术员位）必须失效
    if (previousPhone != null && previousPhone != _user!.phone) {
      unawaited(onMainAccountChanged?.call());
    }
    // 无论能否拉到完整资料都落缓存，保证冷启动后登录态与资料一致
    await _saveUserToCache(_user!);
    // 「记住此设备」开启时保存账号到本机列表，退出后可在登录页一键切换
    final prefs = await SharedPreferences.getInstance();
    final accountPhone = _user!.phone.isNotEmpty ? _user!.phone : (phone ?? '');
    if ((prefs.getBool(_kRememberEnabled) ?? !kIsWeb) &&
        accountPhone.isNotEmpty) {
      final token = _client.accessToken;
      if (token != null && token.isNotEmpty) {
        await upsertSavedAccount(
          SavedAccount(
            phone: accountPhone,
            token: token,
            // fyauth 账号随存轮换 refresh：切换账号时先续期再验证（15 分钟 JWT 必然过期）
            refreshToken: _client.refreshToken ?? '',
            tokenKind: _client.tokenKind,
            nickname: _user?.nickname ?? '',
            avatarUrl: _user?.avatarUrl ?? '',
            role: _user?.role ?? 'user',
            savedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
    }
    // 新登录会话：丢弃快照中可能残留的旧账号工单
    unawaited(WidgetSnapshotService.refreshUser(resetTickets: true));
  }

  // 「记住此设备」开关：关闭时清空本机保存的账号列表
  Future<void> setRememberEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRememberEnabled, enabled);
    if (!enabled) {
      await prefs.remove(_kSavedAccounts);
    }
  }

  Future<bool> isRememberEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kRememberEnabled) ?? !kIsWeb;
  }

  Future<bool> hasSavedAccount(String phone) async {
    final list = await loadSavedAccounts();
    return list.any((a) => a.phone == phone);
  }

  // 快捷刷新用户信息
  Future<void> refreshUserInfo() async {
    final userInfo = await _authService.getUserInfo();
    if (userInfo != null) {
      _user = userInfo;
      await _saveUserToCache(userInfo);
      notifyListeners();
      unawaited(WidgetSnapshotService.refreshUser());
    }
  }

  /// 换绑手机号成功后调用：资料与缓存改到新号，本机保存的账号也改键。
  /// 保存的账号以手机号为键，续期同步（_syncSavedAccountTokens）也按它匹配——不改键的话
  /// 这条记录此后拿不到新的 refresh，下次切换过去会用到已轮换的旧值
  Future<void> onPhoneChanged(String oldPhone, String newPhone) async {
    final userInfo = await _authService.getUserInfo();
    final phone = (userInfo?.phone.isNotEmpty ?? false)
        ? userInfo!.phone
        : newPhone;
    if (userInfo != null) {
      _user = userInfo;
      await _saveUserToCache(userInfo);
      notifyListeners();
      unawaited(WidgetSnapshotService.refreshUser());
    }
    final list = await loadSavedAccounts();
    SavedAccount? moved;
    final rest = <SavedAccount>[];
    for (final a in list) {
      if (a.phone == oldPhone && moved == null) {
        moved = a;
      } else if (a.phone != newPhone) {
        rest.add(a); // 新号名下的旧记录让位
      }
    }
    if (moved == null) return;
    rest.add(
      SavedAccount(
        phone: phone,
        token: _client.accessToken ?? moved.token,
        refreshToken: _client.refreshToken ?? moved.refreshToken,
        tokenKind: _client.tokenKind,
        nickname: userInfo?.nickname ?? moved.nickname,
        avatarUrl: userInfo?.avatarUrl ?? moved.avatarUrl,
        role: userInfo?.role ?? moved.role,
        savedAt: moved.savedAt,
      ),
    );
    await _persistSavedAccounts(rest);
  }

  // 更新资料
  Future<bool> updateUserInfo(UserModel newUser) async {
    _isLoading = true;
    notifyListeners();
    final ok = await _authService.setUserInfo(newUser);
    if (ok) {
      _user = newUser;
    }
    _isLoading = false;
    notifyListeners();
    return ok;
  }

  // 更新技术员设置（wants/canDuo/max_concurrent 走 setuser；available 仅管理员可改）
  Future<bool> updateTechSettings({
    required String wants,
    required int canDuo,
    required int maxConcurrent,
  }) async {
    _isLoading = true;
    notifyListeners();
    final ok = await _authService.setTechInfo(
      wants: wants,
      canDuo: canDuo,
      maxConcurrent: maxConcurrent,
    );
    if (ok && _user != null) {
      _user = _user!.copyWith(
        wants: wants,
        canDuo: canDuo,
        maxConcurrent: maxConcurrent,
      );
      // 接单上限变化直接影响小组件上的「可接单余量」
      unawaited(WidgetSnapshotService.refreshUser());
    }
    _isLoading = false;
    notifyListeners();
    return ok;
  }

  // 注销登录
  Future<void> logout() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    final rememberEnabled = prefs?.getBool(_kRememberEnabled) ?? !kIsWeb;

    // 记住此设备时只吊销当前 access token，保留 refresh 令牌族给本机快速登录。
    // 直接吊销整族会让 saved_accounts 里的 refresh 一起失效，点击本机账号就报「已过期」。
    try {
      if (rememberEnabled) {
        await _client.revokeAccessToken();
      } else {
        await _client.revokeSession();
      }
    } catch (_) {}
    await _client.clearToken();
    try {
      await prefs?.remove('cached_user_info');
      // 「记住登录」开启时保留备份 token（服务端 30 天内仍有效），
      // 下次打开 App 或重新登录可静默恢复；关闭状态则一并清除
      if (!rememberEnabled) {
        await prefs?.remove(_kSavedAccounts);
      }
    } catch (_) {}
    _user = null;
    _isLoggedIn = false;
    notifyListeners();
    // 小组件回落到未登录引导态
    unawaited(WidgetSnapshotService.clear());
    // 大修的技术员会话绑定的是飞扬账号，必须随主账号一起结束
    unawaited(onMainAccountChanged?.call());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
