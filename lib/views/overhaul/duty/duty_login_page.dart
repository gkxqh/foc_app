import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../providers/overhaul_provider.dart';
import '../admin/admin_login_page.dart';
import 'workbench_page.dart';

/// 现场值班登录：一次性值班码。
class DutyLoginPage extends StatefulWidget {
  const DutyLoginPage({super.key});

  @override
  State<DutyLoginPage> createState() => _DutyLoginPageState();
}

class _DutyLoginPageState extends State<DutyLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  // 「保存登录状态」默认勾选；但主 App 未登录(共享/游客设备)时
  // 强制不保存凭据且不显示复选框，避免下次启动自动进入值班台
  late final bool _appLoggedIn = context.read<AuthProvider>().user != null;
  bool _remember = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await context.read<OverhaulProvider>().staffShiftLogin(
            _codeController.text.trim(),
            persist: _appLoggedIn && _remember,
          );
      if (!mounted) return;
      if (res.success) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const DutyWorkbenchPage()),
        );
      } else {
        setState(() => _error = res.message ?? '值班码无效，请核对后重试');
        HapticFeedback.heavyImpact();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('现场值班')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.xl),
              Icon(
                Icons.badge_rounded,
                size: 64,
                color: AppTheme.warningOrange.withValues(alpha: 0.5),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                '值班码登录',
                textAlign: TextAlign.center,
                style: AppText.heading,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '值班码由管理员在后台生成发放',
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.xxl),
              TextFormField(
                controller: _codeController,
                decoration: const InputDecoration(
                  labelText: '值班码',
                  prefixIcon: Icon(Icons.key_rounded),
                ),
                autocorrect: false,
                autofillHints: const [AutofillHints.oneTimeCode],
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入值班码' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_appLoggedIn)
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
                  backgroundColor: AppTheme.warningOrange,
                ),
                child: Text(_submitting ? '登录中...' : '进入工作台'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AdminLoginPage()),
                ),
                child: const Text('管理员登录'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
