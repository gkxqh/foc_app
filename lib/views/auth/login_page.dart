import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fy/fy.dart';
import '../../mascot/mascot.dart';
import '../../models/saved_account.dart';
import '../../providers/auth_provider.dart';
import '../../services/passkey_service.dart';
import 'fy_qr_login_panel.dart';
import 'privacy_consent.dart';
import 'qr_login_page.dart';
import 'register_page.dart';

/// 登录页（P3 统一身份认证）：与 IdP 登录页（account.feiyang.ac.cn）同族，
/// 直接用飞扬设计系统（fy）。
/// 层级（对齐 IdP 登录页）：通行密钥（设备支持时单列）→ 统一账号三页签
/// （手机号 / 邮箱 / 扫码，全部 App 内直连 IdP，不跳网页）→ 本机保存账号 →
/// 「旧版登录」折叠区（旧版扫码 / 手机号注册，下线预告）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  int _tab = 0; // 0=手机号 1=邮箱 2=扫码（统一飞扬账号通道）
  // Web 默认不记住设备；移动端沿用历史默认。读取本地偏好后覆盖。
  bool _rememberLogin = !kIsWeb;
  bool _fyLoading = false;
  bool _legacyOpen = false; // 「旧版登录」折叠区默认收起
  // 应用内通行密钥直连（Android 原生，非浏览器通道）；设备不支持则不显示入口
  bool _passkeyAvailable = false;
  bool _passkeyLoading = false;
  List<SavedAccount> _savedAccounts = [];
  String? _switchingPhone;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _rememberLogin = prefs.getBool('remember_enabled') ?? !kIsWeb;
      });
    });
    _loadSavedAccounts();
    PasskeyService.instance.isAvailable().then((ok) {
      if (!mounted || !ok) return;
      setState(() => _passkeyAvailable = true);
    });
  }

  /// 全局「记住此设备」：所有登录方式共用，关闭时立即清空本机保存账号。
  Future<void> _setRemember(bool next) async {
    setState(() => _rememberLogin = next);
    if (!mounted) return;
    await context.read<AuthProvider>().setRememberEnabled(next);
    if (!mounted) return;
    if (!next) {
      setState(() => _savedAccounts = const []);
    } else {
      await _loadSavedAccounts();
    }
  }

  @override
  void dispose() {
    _accountController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedAccounts() async {
    final list = await context.read<AuthProvider>().loadSavedAccounts();
    if (mounted) setState(() => _savedAccounts = list);
  }

  // 点击已保存账号：静默验证直接进入
  Future<void> _switchToAccount(SavedAccount account) async {
    if (_switchingPhone != null) return;
    setState(() => _switchingPhone = account.phone);

    final auth = context.read<AuthProvider>();
    final err = await auth.switchToSavedAccount(account);

    if (!mounted) return;
    setState(() => _switchingPhone = null);

    if (err == null) {
      Navigator.pop(context);
    } else {
      showFyToast(context, err, tone: FyTone.danger);
      await _loadSavedAccounts();
    }
  }

  Future<void> _removeAccount(SavedAccount account) async {
    final ok = await showFyConfirm(
      context,
      en: 'SAVED ACCOUNT',
      title: '删除保存的账号',
      body: '删除后（${account.maskedPhone}）再次登录需要重新验证，确认删除？',
      confirmText: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    await context.read<AuthProvider>().removeSavedAccount(account.phone);
    await _loadSavedAccounts();
  }

  // 首次登录前展示个人信息收集与使用声明（合规要求，与注册页共用）
  Future<bool> _ensurePrivacyAgreed() => ensurePrivacyAgreed(context);

  bool get _isPhoneChannel => _tab == 0;

  /// 切换登录页签；进入扫码前先确认隐私声明（首次登录合规要求）。
  Future<void> _setTab(int next) async {
    if (next == _tab) return;
    if (next == 2 && !await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    setState(() {
      _tab = next;
      _codeController.clear();
    });
  }

  void _completeLogin() {
    showFyToast(context, '登录成功！', tone: FyTone.ok);
    Navigator.pop(context);
  }

  String? _validateAccount() {
    final account = _accountController.text.trim();
    if (_isPhoneChannel) {
      return RegExp(r'^1\d{10}$').hasMatch(account)
          ? null
          : '请输入正确的11位手机号码';
    }
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(account)
        ? null
        : '请输入正确的邮箱地址';
  }

  // 统一身份认证登录（主入口）：App 内直连 IdP，不跳浏览器
  Future<void> _fyLogin() async {
    if (_fyLoading) return;
    final accountErr = _validateAccount();
    if (accountErr != null) {
      showFyToast(context, accountErr, tone: FyTone.danger);
      return;
    }
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      showFyToast(
        context,
        _isPhoneChannel ? '请输入短信验证码' : '请输入邮箱验证码',
        tone: FyTone.danger,
      );
      return;
    }
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    setState(() => _fyLoading = true);
    final err = await context.read<AuthProvider>().loginWithFyDirect(
      channel: _isPhoneChannel ? 'phone' : 'email',
      account: _accountController.text.trim(),
      code: code,
    );
    if (!mounted) return;
    setState(() => _fyLoading = false);
    if (err == null) {
      _completeLogin();
    } else {
      showFyToast(context, err, tone: FyTone.danger);
    }
  }

  // 应用内通行密钥直连（Android）：本机生物识别过验，不跳浏览器。
  // 「已取消登录」与统一登录同口径静默。
  Future<void> _passkeyLogin() async {
    if (_passkeyLoading) return;
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    setState(() => _passkeyLoading = true);
    final err = await context.read<AuthProvider>().loginWithPasskey();
    if (!mounted) return;
    setState(() => _passkeyLoading = false);
    if (err == null) {
      _completeLogin();
    } else if (err != '已取消登录') {
      showFyToast(context, err, tone: FyTone.danger);
    }
  }

  // 旧版扫码登录：走云上飞扬旧接口（仅保留在「旧版登录」折叠区）
  Future<void> _openLegacyQrLogin() async {
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    final ok = await pushFyPage<bool>(context, const QrLoginPage());
    if (!mounted || ok != true) return;
    _completeLogin();
  }

  // App 内直连发送 IdP 验证码（手机号 / 邮箱）
  Future<void> _sendCode(AuthProvider auth) async {
    final accountErr = _validateAccount();
    if (accountErr != null) {
      showFyToast(context, accountErr, tone: FyTone.danger);
      return;
    }
    final err = await auth.sendFyDirectCode(
      channel: _isPhoneChannel ? 'phone' : 'email',
      account: _accountController.text.trim(),
    );
    if (!mounted) return;
    if (err == null) {
      showFyToast(context, '验证码已发送，请注意查收', tone: FyTone.ok);
    } else {
      showFyToast(context, err, tone: FyTone.danger);
    }
  }

  // 手机号注册（App 内直接注册，过渡期通道）
  Future<void> _openRegister() async {
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    final ok = await pushFyPage<bool>(context, const RegisterPage());
    if (!mounted) return;
    if (ok == true) {
      Navigator.of(context).pop();
      return;
    }
    await _loadSavedAccounts();
  }

  @override
  Widget build(BuildContext context) {
    // 跟随应用主题（我的 → 外观），本页不再有自己的主题开关
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: FySystemUi.of(context),
      child: Scaffold(
        backgroundColor: FyColors.of(context).paper,
        body: Builder(
          builder: (context) {
            final c = FyColors.of(context);
            final auth = context.watch<AuthProvider>();
            return SafeArea(
              child: Stack(
                children: [
                  const Positioned.fill(child: FyGround()),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: FyIconButton(
                      icon: Icons.arrow_back,
                      label: '返回',
                      onTap: () => Navigator.maybePop(context),
                    ),
                  ),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, cons) {
                        final wide = cons.maxWidth >= 720;
                        return Center(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(
                              24,
                              wide ? 32 : 72,
                              24,
                              32,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: wide ? 560 : 640,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      const Expanded(
                                        child: FyBrand(
                                          eyebrow: 'FEIYANG',
                                          en: 'SIGN IN',
                                          zh: '登录云上飞扬',
                                        ),
                                      ),
                                      // 迎宾吉祥物：不挤占登录按钮，点击可互动
                                      MascotInteractive(
                                        MascotPose.salute,
                                        slot: MascotSlot.login,
                                        height: wide ? 150 : 104,
                                        semanticLabel: '飞扬娘敬礼迎宾',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '四川大学飞扬俱乐部 · 设备报修一体化平台',
                                    style: FyType.mono(12, color: c.dim),
                                  ),
                                  const SizedBox(height: 32),

                                  // 主入口：统一飞扬账号（对齐 IdP 登录页）
                                  // 应用内通行密钥直连：仅设备可用时出现（Android 原生）
                                  if (_passkeyAvailable) ...[
                                    FyButton(
                                      '使用通行密钥登录',
                                      large: true,
                                      expand: true,
                                      busy: _passkeyLoading,
                                      onPressed: _passkeyLogin,
                                    ),
                                    const SizedBox(height: 12),
                                    const FyDivider(label: '或使用'),
                                  ],
                                  const SizedBox(height: 12),
                                  FySegmented(
                                    options: const ['手机号', '邮箱', '扫码'],
                                    current: _tab,
                                    onChanged: (i) => _setTab(i),
                                  ),
                                  const SizedBox(height: 12),
                                  if (_tab == 2)
                                    FyQrLoginPanel(onLoggedIn: _completeLogin)
                                  else
                                    _fyForm(context, auth),
                                  const SizedBox(height: 14),

                                  // 全局记住设备：对统一登录、短信、扫码、注册都生效。
                                  // Web 默认不勾选；关闭时清空本机保存账号。
                                  FyCheckRow(
                                    value: _rememberLogin,
                                    onChanged: _setRemember,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '记住此设备',
                                          style: FyType.text(
                                            13,
                                            weight: 600,
                                            color: c.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _rememberLogin
                                              ? '30 天内重新打开无需再次验证'
                                              : '退出后不保留本机快速登录凭据',
                                          style: FyType.text(
                                            11.5,
                                            color: c.dim,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  // 本机保存账号（快速切换）
                                  if (_savedAccounts.isNotEmpty) ...[
                                    const FyMono(
                                      '// 本机账号',
                                      size: 11,
                                      spacing: 2,
                                    ),
                                    const SizedBox(height: 8),
                                    for (final a in _savedAccounts)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: _SavedAccountRow(
                                          account: a,
                                          switching: _switchingPhone == a.phone,
                                          onTap: () => _switchToAccount(a),
                                          onRemove: () => _removeAccount(a),
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                  ],

                                  // 「旧版登录」折叠区（旧版扫码 / 手机号注册，下线预告）
                                  FyDivider(
                                    label: '旧版登录',
                                    expanded: _legacyOpen,
                                    onTap: () => setState(
                                      () => _legacyOpen = !_legacyOpen,
                                    ),
                                  ),
                                  if (_legacyOpen) ...[
                                    const SizedBox(height: 8),
                                    FyPanel(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      accentEdge: true,
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 1,
                                            ),
                                            child: Icon(
                                              Icons.warning_amber_rounded,
                                              size: 15,
                                              color: c.warn,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '此方式将在后续版本中下线，请及时迁移至统一飞扬账号',
                                              style: FyType.text(
                                                12,
                                                color: c.warn,
                                                height: 1.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FyNumberedRow(
                                      no: 'NO.01',
                                      accentNo: true,
                                      title: '扫码登录',
                                      onTap: _openLegacyQrLogin,
                                    ),
                                    FyNumberedRow(
                                      no: 'NO.02',
                                      accentNo: true,
                                      title: '手机号注册',
                                      onTap: _openRegister,
                                    ),
                                  ],

                                  const SizedBox(height: 40),
                                  const FyMono(
                                    '// SCU FEIYANG CLUB · FOC',
                                    size: 11,
                                    spacing: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// 飞扬账号登录表单（App 内直连 IdP：手机号/邮箱 + 验证码，不跳网页）。
  /// 输入框的直角、细线、聚焦强调色由主题统一提供。
  Widget _fyForm(BuildContext context, AuthProvider auth) {
    final isPhone = _isPhoneChannel;
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _accountController,
          keyboardType: isPhone
              ? TextInputType.phone
              : TextInputType.emailAddress,
          inputFormatters: isPhone
              ? [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ]
              : [LengthLimitingTextInputFormatter(128)],
          decoration: InputDecoration(
            labelText: isPhone ? '手机号码' : '飞扬邮箱',
            helperText: isPhone
                ? '未注册的手机号验证后将自动创建账号'
                : '邮箱需先绑定飞扬账号',
            helperStyle: FyType.text(11, color: c.dim),
            prefixIcon: Icon(
              isPhone
                  ? Icons.phone_android_rounded
                  : Icons.mail_outline_rounded,
              size: 19,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: _isPhoneChannel ? '短信验证码' : '邮箱验证码',
                  prefixIcon: const Icon(Icons.lock_clock_outlined, size: 19),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste_rounded, size: 17),
                    tooltip: '粘贴验证码',
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (!context.mounted) return;
                      final code = data?.text?.trim() ?? '';
                      if (RegExp(r'^\d{6}$').hasMatch(code)) {
                        _codeController.text = code;
                      } else {
                        showFyToast(
                          context,
                          '剪贴板中没有可用的验证码',
                          tone: FyTone.warn,
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 88,
              child: FyButton(
                auth.isCountingDown ? '${auth.countdown}s' : '发送',
                kind: FyButtonKind.ghost,
                large: true,
                expand: true,
                onPressed: auth.isCountingDown ? null : () => _sendCode(auth),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FyButton(
          '登录',
          large: true,
          expand: true,
          busy: _fyLoading,
          onPressed: _fyLogin,
        ),
      ],
    );
  }
}

/// 已保存账号行（本机快速切换）。
class _SavedAccountRow extends StatelessWidget {
  const _SavedAccountRow({
    required this.account,
    required this.switching,
    required this.onTap,
    required this.onRemove,
  });

  final SavedAccount account;
  final bool switching;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final a = account;
    final name = a.nickname.isNotEmpty ? a.nickname : a.maskedPhone;
    return FyPanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: switching ? null : onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              FyAvatar(
                size: 36,
                fallback: name,
                image: a.avatarUrl.isNotEmpty
                    ? CachedNetworkImageProvider(a.avatarUrl)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FyType.text(14, weight: 600, color: c.ink),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        FyMono(a.maskedPhone, size: 11),
                        if (a.role == 'technician') ...[
                          const SizedBox(width: 6),
                          const FyTag('技术员', tone: FyTone.accent),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (switching)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: FyMono('切换中', size: 11),
                )
              else
                FyIconButton(
                  icon: Icons.close,
                  size: 18,
                  label: '删除此账号',
                  onTap: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
