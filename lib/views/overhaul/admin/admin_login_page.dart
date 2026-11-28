import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../providers/overhaul_provider.dart';
import 'admin_page.dart';

/// 管理员账号密码登录（大修后台管理专用）。
class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _remember = true; // 「保存登录状态」默认勾选，延续历史行为
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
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
          MaterialPageRoute(builder: (_) => const AdminPage()),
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
    return Scaffold(
      appBar: AppBar(title: const Text('管理员登录')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.xl),
              Icon(
                Icons.admin_panel_settings_rounded,
                size: 64,
                color: const Color(0xFF8E6BB1).withValues(alpha: 0.5),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                '大修管理后台',
                textAlign: TextAlign.center,
                style: AppText.heading,
              ),
              const SizedBox(height: AppSpacing.xxl),
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: '账号',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                autocorrect: false,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入账号' : null,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: '密码',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                obscureText: true,
                validator: (v) => (v == null || v.isEmpty) ? '请输入密码' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              CheckboxListTile(
                value: _remember,
                onChanged: (v) => setState(() => _remember = v ?? true),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('保存登录状态'),
                // 勾选(默认)不显示说明；取消勾选时提示后果
                subtitle: _remember
                    ? null
                    : Text(
                        '仅本次有效，退出 App 后需重新登录',
                        style: AppText.captionSm,
                      ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppText.caption.copyWith(color: AppTheme.errorRed),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8E6BB1),
                ),
                child: Text(_submitting ? '登录中...' : '登录'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
