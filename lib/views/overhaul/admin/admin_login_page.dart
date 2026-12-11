import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../fy/fy.dart';
import '../../../providers/overhaul_provider.dart';
import 'admin_page.dart';

/// 管理员账号密码登录（大修后台管理专用）。
class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _remember = true; // 「保存登录状态」默认勾选，延续历史行为
  bool _submitting = false;
  String? _error;
  String? _usernameError;
  String? _passwordError;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    // 校验对齐原表单规则：账号、密码必填
    final usernameError =
        _usernameController.text.trim().isEmpty ? '请输入账号' : null;
    final passwordError =
        _passwordController.text.isEmpty ? '请输入密码' : null;
    setState(() {
      _usernameError = usernameError;
      _passwordError = passwordError;
    });
    if (usernameError != null || passwordError != null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await context.read<OverhaulProvider>().staffAdminLogin(
            _usernameController.text.trim(),
            _passwordController.text,
            persist: _remember,
          );
      if (!mounted) return;
      if (res.success) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pushReplacement(
          FyPageRoute(builder: (_) => const AdminPage()),
        );
      } else {
        setState(() => _error = res.message ?? '登录失败，请检查账号密码');
        HapticFeedback.heavyImpact();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'STAFF ADMIN',
      title: '大修管理后台',
      body: FyBody(
        maxWidth: 520,
        children: [
          const SizedBox(height: 24),
          FyPanel(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyEyebrow('ACCOUNT', slash: true),
                const SizedBox(height: 4),
                Text(
                  '管理员登录',
                  style: FyType.disp(
                    22,
                    weight: 700,
                    color: FyColors.of(context).ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 20),
                FyField(
                  controller: _usernameController,
                  label: '账号',
                  hint: '请输入账号',
                  error: _usernameError,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    if (_usernameError != null) {
                      setState(() => _usernameError = null);
                    }
                  },
                ),
                const SizedBox(height: 14),
                _PasswordField(
                  controller: _passwordController,
                  error: _passwordError,
                  onSubmitted: (_) => _submit(),
                  onChanged: () {
                    if (_passwordError != null) {
                      setState(() => _passwordError = null);
                    }
                  },
                ),
                const SizedBox(height: 6),
                FyCheckRow(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '保存登录状态',
                        style: FyType.text(
                          14,
                          weight: 500,
                          color: FyColors.of(context).ink2,
                        ),
                      ),
                      if (!_remember) ...[
                        const SizedBox(height: 2),
                        Text(
                          '仅本次有效，退出 App 后需重新登录',
                          style: FyType.text(
                            12,
                            color: FyColors.of(context).dim,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  FyNotice(_error!, tone: FyTone.danger),
                ],
                const SizedBox(height: 16),
                FyButton(
                  '登录',
                  large: true,
                  expand: true,
                  busy: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 密码输入框：fy 外壳（FyFieldBox）+ 系统 obscured TextField。
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.error,
    required this.onSubmitted,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String? error;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onChanged;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  final _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_syncFocus);
  }

  void _syncFocus() => setState(() => _focused = _focus.hasFocus);

  @override
  void dispose() {
    _focus
      ..removeListener(_syncFocus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('密码', style: FyType.text(14, weight: 500, color: c.ink2)),
        const SizedBox(height: 8),
        FyFieldBox(
          focused: _focused,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: widget.onSubmitted,
            onChanged: (_) => widget.onChanged(),
            cursorColor: c.accent,
            style: FyType.text(15, color: c.ink, height: 1.3),
            decoration: const InputDecoration.collapsed(hintText: '请输入密码'),
          ),
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.error!,
            style: FyType.text(12, color: c.danger, height: 1.4),
          ),
        ],
      ],
    );
  }
}
