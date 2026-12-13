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
import 'privacy_consent.dart';
import 'qr_login_page.dart';
import 'register_page.dart';

/// 登录页（P3 统一身份认证）：与 IdP 登录页（account.feiyang.ac.cn）同族，
/// 直接用飞扬设计系统（fy）。
/// 层级：飞扬账号登录（红底切角主按钮，唯一入口级）→ 本机保存账号 →
/// 「其他方式」折叠区（NO.01 短信 / NO.02 扫码 / NO.03 注册，过渡期兜底）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  // Web 默认不记住设备；移动端沿用历史默认。读取本地偏好后覆盖。
  bool _rememberLogin = !kIsWeb;
  bool _fyLoading = false;
  bool _othersOpen = false; // 「其他方式」折叠区默认收起
  bool _smsOpen = false; // NO.01 短信表单展开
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
    _phoneController.dispose();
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

  // 统一身份认证登录（主入口）：系统浏览器四通道，未注册自动建号
  Future<void> _fyLogin() async {
    if (_fyLoading) return;
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    setState(() => _fyLoading = true);
    final err = await context.read<AuthProvider>().loginWithFyAuth();
    if (!mounted) return;
    setState(() => _fyLoading = false);
    if (err == null) {
      showFyToast(context, '登录成功！', tone: FyTone.ok);
      Navigator.pop(context);
    } else if (err != '已取消登录') {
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
      showFyToast(context, '登录成功！', tone: FyTone.ok);
      Navigator.pop(context);
    } else if (err != '已取消登录') {
      showFyToast(context, err, tone: FyTone.danger);
    }
  }

  // 扫码登录：用已登录设备扫码授权（过渡期兜底通道）
  Future<void> _openQrLogin() async {    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const QrLoginPage()),
    );
    if (!mounted || ok != true) return;
    showFyToast(context, '登录成功！', tone: FyTone.ok);
    Navigator.pop(context);
  }

  Future<void> _sendCode() async {
    final phone = _phoneController.text.trim();
    if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
      showFyToast(context, '请输入正确的11位手机号码', tone: FyTone.danger);
      return;
    }

    final auth = context.read<AuthProvider>();
    final res = await auth.sendSmsCode(phone);

    if (!mounted) return;

    if (res.success) {
      showFyToast(context, '验证码已发送，请注意查收', tone: FyTone.ok);
    } else {
      showFyToast(context, res.message ?? '验证码发送失败', tone: FyTone.danger);
    }
  }

  // 短信验证码登录（过渡期兜底通道）
  Future<void> _smsLogin() async {
    final phone = _phoneController.text.trim();
    final code = _codeController.text.trim();

    if (phone.isEmpty) {
      showFyToast(context, '请填写手机号码', tone: FyTone.danger);
      return;
    }
    if (code.isEmpty) {
      showFyToast(context, '请输入短信验证码', tone: FyTone.danger);
      return;
    }

    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;

    final auth = context.read<AuthProvider>();
    final ok = await auth.verifyAndLogin(phone, code);
    if (!mounted) return;

    if (ok) {
      showFyToast(context, '登录成功！', tone: FyTone.ok);
      Navigator.pop(context);
    } else {
      showFyToast(context, '验证码错误或登录失败', tone: FyTone.danger);
    }
  }

  // 手机号注册（App 内直接注册，过渡期通道）
  Future<void> _openRegister() async {
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterPage()),
    );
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

                                  // 主入口：飞扬账号登录（红底切角）
                                  FyButton(
                                    '飞扬账号登录',
                                    large: true,
                                    expand: true,
                                    busy: _fyLoading,
                                    onPressed: _fyLogin,
                                  ),
                                  // 应用内通行密钥直连：仅设备可用时出现（Android 原生）
                                  if (_passkeyAvailable) ...[
                                    const SizedBox(height: 10),
                                    FyButton(
                                      '通行密钥直接登录',
                                      kind: FyButtonKind.ghost,
                                      expand: true,
                                      busy: _passkeyLoading,
                                      onPressed: _passkeyLogin,
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Center(
                                    child: FyMono(
                                      '通行密钥 / 扫码 / 邮箱 / 手机号 · 未注册自动创建账号',
                                      size: 11,
                                    ),
                                  ),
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

                                  // 「其他方式」折叠区
                                  FyDivider(
                                    label: '其他方式',
                                    expanded: _othersOpen,
                                    onTap: () => setState(
                                      () => _othersOpen = !_othersOpen,
                                    ),
                                  ),
                                  if (_othersOpen) ...[
                                    const SizedBox(height: 4),
                                    FyNumberedRow(
                                      no: 'NO.01',
                                      accentNo: true,
                                      title: '短信验证码登录',
                                      // 换成上下箭头：这一行是折叠开关，不是跳转
                                      trailing: Icon(
                                        _smsOpen
                                            ? Icons.expand_less
                                            : Icons.expand_more,
                                        size: 18,
                                        color: c.dim,
                                      ),
                                      onTap: () =>
                                          setState(() => _smsOpen = !_smsOpen),
                                    ),
                                    if (_smsOpen)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          top: 8,
                                          bottom: 14,
                                        ),
                                        child: _smsForm(context, auth),
                                      ),
                                    FyNumberedRow(
                                      no: 'NO.02',
                                      accentNo: true,
                                      title: '扫码登录',
                                      onTap: _openQrLogin,
                                    ),
                                    FyNumberedRow(
                                      no: 'NO.03',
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

  /// 短信验证码表单（其他方式 NO.01 展开；过渡期兜底通道）。
  /// 输入框的直角、细线、聚焦强调色由主题统一提供。
  Widget _smsForm(BuildContext context, AuthProvider auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          decoration: const InputDecoration(
            labelText: '手机号码',
            prefixIcon: Icon(Icons.phone_android_rounded, size: 19),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '短信验证码',
                  prefixIcon: const Icon(Icons.lock_clock_outlined, size: 19),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste_rounded, size: 17),
                    tooltip: '粘贴验证码',
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (!context.mounted) return;
                      final code = data?.text?.trim() ?? '';
                      if (RegExp(r'^\d{4,6}$').hasMatch(code)) {
                        _codeController.text = code;
                      } else {
                        showFyToast(context, '剪贴板中没有可用的验证码', tone: FyTone.warn);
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
                onPressed: auth.isCountingDown ? null : _sendCode,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // 幽灵按钮：视觉重量低于统一登录（过渡期兜底通道）
        FyButton(
          '验证码登录',
          kind: FyButtonKind.ghost,
          large: true,
          expand: true,
          busy: auth.isLoading,
          onPressed: _smsLogin,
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
