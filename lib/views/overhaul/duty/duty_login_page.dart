import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../fy/fy.dart';
import '../../../providers/auth_provider.dart';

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
    if (_submitting) return;
    if (_codeController.text.trim().isEmpty) {
      setState(() => _error = '请输入值班码');
      return;
    }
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
    final c = FyColors.of(context);
    return FyPage(
      en: 'DUTY LOGIN',
      title: '现场值班',
      body: FyBody(
        maxWidth: 480,
        children: [
          const SizedBox(height: 24),
          FyPair('ACCESS CODE', '值班码登录'),
          const SizedBox(height: 4),
          FyMono('值班码由管理员在后台生成发放', size: 11),
          const SizedBox(height: 18),
          // 表单是资料展示区：直角细线框面板，不切角
          FyPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(
                  controller: _codeController,
                  label: '值班码',
                  hint: '输入一次性值班码',
                  error: _error,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                if (_appLoggedIn) ...[
                  const SizedBox(height: 12),
                  FyCheckRow(
                    value: _remember,
                    onChanged: (v) => setState(() => _remember = v),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '保存登录状态',
                          style: FyType.text(14, weight: 500, color: c.ink2),
                        ),
                        // 取消勾选时提示后果
                        if (!_remember)
                          Text(
                            '仅本次有效，退出 App 后需重新登录',
                            style: FyType.text(12, color: c.dim, height: 1.4),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FyButton(
                  _submitting ? '登录中...' : '进入工作台',
                  large: true,
                  expand: true,
                  busy: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),
                const SizedBox(height: 10),
                FyButton(
                  '管理员登录',
                  kind: FyButtonKind.ghost,
                  expand: true,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminLoginPage()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
