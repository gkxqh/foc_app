import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/saved_account.dart';
import '../../providers/auth_provider.dart';
import '../common/app_snackbar.dart';
import '../common/confirm_dialog.dart';
import 'privacy_consent.dart';
import 'qr_login_page.dart';
import 'register_page.dart';

/// 登录页（P3 统一身份认证）：foc 红工业风，与 IdP 登录页（account.feiyang.ac.cn）、
/// 志愿积分门户登录同族——黑底/纸白双主题、红强调填充、9px 切角、宽拉丁 + 粗中文。
/// 层级：飞扬账号登录（红底切角主按钮，唯一入口级）→ 本机保存账号 →
/// 「其他方式」折叠区（NO.01 短信 / NO.02 扫码 / NO.03 注册，过渡期兜底）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  // ── 工业风调色（深色默认 / 纸白浅色，与 fy-ui.css 同源）──
  static const _dark = _Pal(
    bg: Color(0xFF0d0d0f),
    panel: Color(0xFF17181c),
    line: Color(0xFF2a2c33),
    tx: Color(0xFFf2f1ec),
    dim: Color(0xFF9b9ba2),
    accent: Color(0xFFff5340),
    onAccent: Color(0xFF17181c),
  );
  static const _light = _Pal(
    bg: Color(0xFFf4f4f2),
    panel: Color(0xFFffffff),
    line: Color(0xFFd9d9d6),
    tx: Color(0xFF17181c),
    dim: Color(0xFF6b6b70),
    accent: Color(0xFFff5340),
    onAccent: Color(0xFF17181c),
  );

  static const _mono = 'IBM Plex Mono';
  static const _disp = 'Chakra Petch';

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  bool _rememberLogin = true;
  bool _fyLoading = false;
  bool _othersOpen = false; // 「其他方式」折叠区默认收起
  bool _smsOpen = false; // NO.01 短信表单展开
  bool _darkTheme = true; // 登录页主题（独立于应用主题，仅本页持久化）
  List<SavedAccount> _savedAccounts = [];
  String? _switchingPhone;

  _Pal get _p => _darkTheme ? _dark : _light;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _rememberLogin = prefs.getBool('remember_enabled') ?? true;
        _darkTheme = prefs.getString('fy_login_theme') != 'light';
      });
    });
    _loadSavedAccounts();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _toggleTheme() async {
    setState(() => _darkTheme = !_darkTheme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('fy_login_theme', _darkTheme ? 'dark' : 'light');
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
      showAppSnackBar(context, err, type: SnackBarType.error);
      await _loadSavedAccounts();
    }
  }

  Future<void> _removeAccount(SavedAccount account) async {
    final ok = await showConfirmDialog(
      context,
      title: '删除保存的账号',
      content: '删除后（${account.maskedPhone}）再次登录需要重新验证，确认删除？',
      confirmText: '删除',
      danger: true,
    );
    if (ok != true || !mounted) return;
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
      showAppSnackBar(context, '登录成功！', type: SnackBarType.success);
      Navigator.pop(context);
    } else if (err != '已取消登录') {
      showAppSnackBar(context, err, type: SnackBarType.error);
    }
  }

  // 扫码登录：用已登录设备扫码授权（过渡期兜底通道）
  Future<void> _openQrLogin() async {
    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const QrLoginPage()),
    );
    if (!mounted || ok != true) return;
    showAppSnackBar(context, '登录成功！', type: SnackBarType.success);
    Navigator.pop(context);
  }

  void _sendCode() async {
    final phone = _phoneController.text.trim();
    if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
      showAppSnackBar(context, '请输入正确的11位手机号码', type: SnackBarType.error);
      return;
    }

    final auth = context.read<AuthProvider>();
    final res = await auth.sendSmsCode(phone);

    if (!mounted) return;

    if (res.success) {
      showAppSnackBar(context, '验证码已发送，请注意查收', type: SnackBarType.success);
    } else {
      showAppSnackBar(context, res.message ?? '验证码发送失败', type: SnackBarType.error);
    }
  }

  // 短信验证码登录（过渡期兜底通道）
  Future<void> _smsLogin() async {
    final phone = _phoneController.text.trim();
    final code = _codeController.text.trim();

    if (phone.isEmpty) {
      showAppSnackBar(context, '请填写手机号码', type: SnackBarType.error);
      return;
    }
    if (code.isEmpty) {
      showAppSnackBar(context, '请输入短信验证码', type: SnackBarType.error);
      return;
    }

    if (!await _ensurePrivacyAgreed()) return;
    if (!mounted) return;

    final auth = context.read<AuthProvider>();
    final ok = await auth.verifyAndLogin(phone, code);
    if (!mounted) return;

    if (ok) {
      showAppSnackBar(context, '登录成功！', type: SnackBarType.success);
      Navigator.pop(context);
    } else {
      showAppSnackBar(context, '验证码错误或登录失败', type: SnackBarType.error);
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
    final auth = context.watch<AuthProvider>();
    final p = _p;

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Stack(
          children: [
            // 顶部：返回 + THEME 切换
            Positioned(
              left: 8,
              top: 8,
              child: _GhostIconBtn(
                p: p,
                icon: Icons.arrow_back,
                onTap: () => Navigator.maybePop(context),
              ),
            ),
            Positioned(
              right: 16,
              top: 14,
              child: _ThemeBtn(p: p, dark: _darkTheme, onTap: _toggleTheme),
            ),
            Positioned.fill(
              child: LayoutBuilder(builder: (context, cons) {
                final wide = cons.maxWidth >= 720;
                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(24, wide ? 32 : 64, 24, 32),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 560 : 640),
                      child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('// FEIYANG', style: _monoStyle(p, 12, p.dim, 3)),
                    const SizedBox(height: 10),
                    Text('SIGN IN',
                        style: TextStyle(
                            fontFamily: _disp,
                            fontWeight: FontWeight.w700,
                            fontSize: 34,
                            height: 1.0,
                            color: p.tx)),
                    const SizedBox(height: 6),
                    Text('登录云上飞扬',
                        style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: p.tx)),
                    const SizedBox(height: 6),
                    Text('四川大学飞扬俱乐部 · 设备报修一体化平台',
                        style: _monoStyle(p, 12, p.dim)),
                    const SizedBox(height: 32),

                    // 主入口：飞扬账号登录（红底切角）
                    _CutBtn(
                      p: p,
                      label: _fyLoading ? null : '飞扬账号登录',
                      loading: _fyLoading,
                      onTap: _fyLogin,
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        '通行密钥 / 扫码 / 邮箱 / 手机号 · 未注册自动创建账号',
                        style: _monoStyle(p, 11, p.dim),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // 本机保存账号（QQ 式快速切换）
                    if (_savedAccounts.isNotEmpty) ...[
                      Text('// 本机账号', style: _monoStyle(p, 11, p.dim, 2)),
                      const SizedBox(height: 8),
                      ..._savedAccounts.map((a) => _SavedRow(
                            p: p,
                            account: a,
                            switching: _switchingPhone == a.phone,
                            mono: _mono,
                            onTap: () => _switchToAccount(a),
                            onRemove: () => _removeAccount(a),
                          )),
                      const SizedBox(height: 20),
                    ],

                    // 「其他方式」折叠区
                    _OthersDivider(p: p, mono: _mono, open: _othersOpen, onTap: () {
                      setState(() => _othersOpen = !_othersOpen);
                    }),
                    if (_othersOpen) ...[
                      const SizedBox(height: 10),
                      _NoRow(
                        p: p,
                        no: 'NO.01',
                        label: _smsOpen ? '短信验证码登录 ▴' : '短信验证码登录',
                        onTap: () => setState(() => _smsOpen = !_smsOpen),
                      ),
                      if (_smsOpen)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _SmsForm(
                            p: p,
                            mono: _mono,
                            auth: auth,
                            phoneController: _phoneController,
                            codeController: _codeController,
                            rememberLogin: _rememberLogin,
                            onRemember: (v) async {
                              setState(() => _rememberLogin = v ?? true);
                              final prefs = await SharedPreferences.getInstance();
                              await prefs.setBool('remember_enabled', _rememberLogin);
                            },
                            onSend: _sendCode,
                            onLogin: _smsLogin,
                          ),
                        ),
                      _NoRow(
                        p: p,
                        no: 'NO.02',
                        label: '扫码登录',
                        onTap: _openQrLogin,
                      ),
                      _NoRow(
                        p: p,
                        no: 'NO.03',
                        label: '手机号注册',
                        onTap: _openRegister,
                      ),
                    ],

                    const SizedBox(height: 40),
                    Text('// SCU FEIYANG CLUB · FOC',
                        style: _monoStyle(p, 11, p.dim, 2)),
                  ],
                ),
              ),
            ),
          );
      }),
        ),
      ],
    ),
  ),
  );
  }

  TextStyle _monoStyle(_Pal p, double size, Color color, [double? spacing]) =>
      TextStyle(
          fontFamily: _mono,
          fontWeight: FontWeight.w500,
          fontSize: size,
          letterSpacing: spacing,
          color: color);
}

// ─────────────────────────── 调色板 ───────────────────────────

class _Pal {
  final Color bg;
  final Color panel;
  final Color line;
  final Color tx;
  final Color dim;
  final Color accent;
  final Color onAccent;
  const _Pal({
    required this.bg,
    required this.panel,
    required this.line,
    required this.tx,
    required this.dim,
    required this.accent,
    required this.onAccent,
  });
}

// ─────────────────────────── 工业风组件 ───────────────────────────

/// 切角裁剪：左上 + 右下各切 [_cut]
class _CutClipper extends CustomClipper<Path> {
  final double cut;
  const _CutClipper(this.cut);
  @override
  Path getClip(Size size) {
    final c = cut;
    return Path()
      ..moveTo(0, c)
      ..lineTo(0, size.height)
      ..lineTo(size.width - c, size.height)
      ..lineTo(size.width, size.height - c)
      ..lineTo(size.width, 0)
      ..lineTo(c, 0)
      ..close();
  }

  @override
  bool shouldReclip(_CutClipper old) => old.cut != cut;
}

/// 红底切角主按钮（飞扬账号登录）
class _CutBtn extends StatelessWidget {
  final _Pal p;
  final String? label;
  final bool loading;
  final Future<void> Function() onTap;
  const _CutBtn({required this.p, required this.label, required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const _CutClipper(9),
      child: Material(
        color: p.accent,
        child: InkWell(
          onTap: loading ? null : onTap,
          child: Container(
            height: 54,
            alignment: Alignment.center,
            child: loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: p.onAccent, strokeWidth: 2),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.account_circle_outlined, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        label ?? '',
                        style: const TextStyle(
                            fontFamily: 'Chakra Petch',
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: Color(0xFF17181c)),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// 幽灵图标按钮（返回等）
class _GhostIconBtn extends StatelessWidget {
  final _Pal p;
  final IconData icon;
  final VoidCallback onTap;
  const _GhostIconBtn({required this.p, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 22, color: p.tx),
        ),
      ),
    );
  }
}

/// THEME 切换按钮（右上角，等宽字体，与 IdP 同款）
class _ThemeBtn extends StatelessWidget {
  final _Pal p;
  final bool dark;
  final VoidCallback onTap;
  const _ThemeBtn({required this.p, required this.dark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  size: 14, color: p.dim),
              const SizedBox(width: 6),
              Text(dark ? 'DARK' : 'LIGHT',
                  style: TextStyle(
                      fontFamily: 'IBM Plex Mono',
                      fontWeight: FontWeight.w500,
                      fontSize: 11,
                      letterSpacing: 2,
                      color: p.dim)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「── 其他方式 ──」折叠分隔
class _OthersDivider extends StatelessWidget {
  final _Pal p;
  final String mono;
  final bool open;
  final VoidCallback onTap;
  const _OthersDivider(
      {required this.p, required this.mono, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          const Expanded(child: Divider(height: 1, thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('其他方式',
                    style: TextStyle(
                        fontFamily: mono,
                        fontWeight: FontWeight.w500,
                        fontSize: 11,
                        letterSpacing: 2,
                        color: p.dim)),
                const SizedBox(width: 6),
                Icon(open ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: p.dim),
              ],
            ),
          ),
          const Expanded(child: Divider(height: 1, thickness: 1)),
        ],
      ),
    );
  }
}

/// 编号行（NO.0x 项目 →）
class _NoRow extends StatelessWidget {
  final _Pal p;
  final String no;
  final String label;
  final VoidCallback onTap;
  const _NoRow({
    required this.p,
    required this.no,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.line, width: 1)),
        ),
        child: Row(
          children: [
            Text(no,
                style: TextStyle(
                    fontFamily: 'IBM Plex Mono',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: p.accent)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.tx)),
            ),
            Icon(Icons.arrow_forward_ios, size: 13, color: p.dim),
          ],
        ),
      ),
    );
  }
}

/// 已保存账号行（本机快速切换）
class _SavedRow extends StatelessWidget {
  final _Pal p;
  final SavedAccount account;
  final bool switching;
  final String mono;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  const _SavedRow({
    required this.p,
    required this.account,
    required this.switching,
    required this.mono,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: p.panel,
        border: Border.all(color: p.line, width: 1),
      ),
      child: ListTile(
        dense: true,
        onTap: switching ? null : onTap,
        leading: CircleAvatar(
          radius: 17,
          backgroundColor: p.line,
          backgroundImage: account.avatarUrl.isNotEmpty
              ? CachedNetworkImageProvider(account.avatarUrl)
              : null,
          child: account.avatarUrl.isNotEmpty
              ? null
              : Text(
                  account.nickname.isNotEmpty
                      ? account.nickname.characters.first
                      : account.maskedPhone.substring(0, 1),
                  style: TextStyle(color: p.tx, fontWeight: FontWeight.bold),
                ),
        ),
        title: Text(
          account.nickname.isNotEmpty ? account.nickname : account.maskedPhone,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.tx),
        ),
        subtitle: Row(
          children: [
            Text(account.maskedPhone,
                style: TextStyle(fontFamily: mono, fontSize: 11, color: p.dim)),
            if (account.role == 'technician') ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: p.accent, width: 1),
                ),
                child: Text('技术员',
                    style: TextStyle(
                        fontFamily: mono, fontSize: 10, color: p.accent)),
              ),
            ],
          ],
        ),
        trailing: switching
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
            : IconButton(
                icon: Icon(Icons.close, size: 18, color: p.dim),
                tooltip: '删除此账号',
                onPressed: onRemove,
              ),
      ),
    );
  }
}

/// 短信验证码表单（其他方式 NO.01 展开；过渡期兜底通道）
class _SmsForm extends StatelessWidget {
  final _Pal p;
  final String mono;
  final AuthProvider auth;
  final TextEditingController phoneController;
  final TextEditingController codeController;
  final bool rememberLogin;
  final ValueChanged<bool?> onRemember;
  final VoidCallback onSend;
  final Future<void> Function() onLogin;

  const _SmsForm({
    required this.p,
    required this.mono,
    required this.auth,
    required this.phoneController,
    required this.codeController,
    required this.rememberLogin,
    required this.onRemember,
    required this.onSend,
    required this.onLogin,
  });

  InputDecoration _dec(_Pal p, String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(fontSize: 13, color: p.dim),
      prefixIcon: Icon(icon, size: 19, color: p.dim),
      suffixIcon: suffix,
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: p.line, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: p.accent, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        TextField(
          controller: phoneController,
          keyboardType: TextInputType.phone,
          style: TextStyle(color: p.tx),
          cursorColor: p.accent,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          decoration: _dec(p, '手机号码', Icons.phone_android_rounded),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                style: TextStyle(color: p.tx),
                cursorColor: p.accent,
                decoration: _dec(p, '短信验证码', Icons.lock_clock_outlined,
                    suffix: IconButton(
                      icon: Icon(Icons.content_paste_rounded,
                          size: 17, color: p.dim),
                      tooltip: '粘贴验证码',
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final data = await Clipboard.getData('text/plain');
                        final code = data?.text?.trim() ?? '';
                        if (RegExp(r'^\d{4,6}$').hasMatch(code)) {
                          codeController.text = code;
                        } else {
                          showAppSnackBarOn(
                              messenger, '剪贴板中没有可用的验证码',
                              type: SnackBarType.warning);
                        }
                      },
                    )),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: auth.isCountingDown ? null : onSend,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(64, 56),
                side: BorderSide(
                    color: auth.isCountingDown ? p.line : p.accent, width: 1),
              ),
              child: Text(auth.isCountingDown ? '${auth.countdown}s' : '发送',
                  style: TextStyle(
                      fontFamily: mono, fontSize: 12, color: p.tx)),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // 幽灵主按钮：1px 红边 + 红字（过渡期兜底通道，视觉重量低于统一登录）
        InkWell(
          onTap: auth.isLoading ? null : onLogin,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: p.accent, width: 1),
            ),
            child: auth.isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: p.accent))
                : Text('验证码登录',
                    style: TextStyle(
                        fontFamily: 'Chakra Petch',
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: p.accent)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: rememberLogin,
                onChanged: onRemember,
                activeColor: p.accent,
                checkColor: p.onAccent,
                side: BorderSide(color: p.dim, width: 1),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('记住此设备 · 30 天内重新打开无需验证码',
                  style: TextStyle(fontSize: 12, color: p.dim)),
            ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}
