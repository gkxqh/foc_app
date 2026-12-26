import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';

/// 接单意愿设置（原「个人设置」，仅技术员使用）。
///
/// 个人资料、头像、校区、手机号与邮箱已全部收口到「账号与安全」；
/// 本页只保留技术员接单意愿、同时接单上限与跨校区接单意愿。
/// 类名保留 `SettingsPage` 以兼容现有预览与路由引用。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _wantsIndex = 2; // 接单意向在 _wantsLetters 中的下标
  bool _canDuo = false;
  int _maxConcurrent = 1; // 同时接单上限（服务端限 1-10）
  bool _isSaving = false;

  static const List<String> _wantsLetters = ['a', 'b', 'c', 'd', 'e'];
  static const Map<String, String> _wantsLabels = {
    'a': '暂停接单 (休整)',
    'b': '减少接单',
    'c': '正常接单',
    'd': '增加接单',
    'e': '全力接单',
  };
  // 分段控件里的两字短标：窄屏单列时 5 段也要放得下
  static const List<String> _wantsShort = ['暂停', '减少', '正常', '增加', '全力'];

  @override
  void initState() {
    super.initState();
    _applyFromAuth();
    // 进入页面时从云端重新拉取：设置可能在其他设备（如小程序/网页）上被修改过
    _syncFromRemote();
  }

  void _applyFromAuth() {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    final wantsLetter = user.wants ?? 'c';
    final idx = _wantsLetters.indexOf(wantsLetter);
    _wantsIndex = idx != -1 ? idx : 2;
    _canDuo = user.canDuo == 1;
    _maxConcurrent = user.maxConcurrent.clamp(1, 10);
  }

  Future<void> _syncFromRemote() async {
    try {
      await context.read<AuthProvider>().refreshUserInfo();
    } catch (_) {
      return; // 网络失败时保留本地快照
    }
    if (!mounted) return;
    setState(_applyFromAuth);
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isTechnician) return;

    setState(() => _isSaving = true);
    final ok = await auth.updateTechSettings(
      wants: _wantsLetters[_wantsIndex],
      canDuo: _canDuo ? 1 : 0,
      maxConcurrent: _maxConcurrent,
    );
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      showFyToast(context, '接单意愿已保存', tone: FyTone.ok);
      Navigator.pop(context);
    } else {
      showFyToast(context, '保存失败，请稍后重试', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isTech = auth.isTechnician;

    return FyPage(
      en: 'TECH PREF',
      title: '接单意愿设置',
      body: FyBody(
        maxWidth: 720,
        children: isTech
            ? [
                _card(context, 'TECH PREF', '技术员接单意愿', _techChildren(context)),
                const SizedBox(height: 18),
                FyButton(
                  '保存修改',
                  large: true,
                  expand: true,
                  busy: _isSaving,
                  onPressed: _isSaving ? null : _saveSettings,
                ),
                const SizedBox(height: 24),
                const Center(child: FyMono('// SCU FEIYANG CLUB · FOC')),
              ]
            : const [
                SizedBox(height: 24),
                FyEmpty(
                  '接单意愿设置仅对技术员开放',
                  subtitle: '个人资料、头像、手机号与邮箱请在「账号与安全」中修改。',
                ),
              ],
      ),
    );
  }

  List<Widget> _techChildren(BuildContext context) {
    final c = FyColors.of(context);
    return [
      Text('接单意向', style: FyType.text(14, weight: 500, color: c.ink2)),
      const SizedBox(height: 8),
      FySegmented(
        options: _wantsShort,
        current: _wantsIndex,
        onChanged: (i) => setState(() => _wantsIndex = i),
      ),
      const SizedBox(height: 6),
      Text(
        '当前：${_wantsLabels[_wantsLetters[_wantsIndex]] ?? ''}',
        style: FyType.text(12, color: c.dim, height: 1.4),
      ),
      const SizedBox(height: 16),
      FySelect(
        label: '同时接单上限',
        options: [for (var i = 1; i <= 10; i++) '$i'],
        value: '$_maxConcurrent',
        onChanged: (v) => setState(() => _maxConcurrent = int.parse(v)),
      ),
      const SizedBox(height: 6),
      Text(
        '同时维修中的工单达到上限后，系统将暂停自动派新单给您',
        style: FyType.text(12, color: c.dim, height: 1.4),
      ),
      const SizedBox(height: 8),
      _switchRow(
        '多校区接单意愿',
        '开启后将支持接收来自其他校区同学的设备报修工单',
        _canDuo,
        (v) => setState(() => _canDuo = v),
      ),
    ];
  }

  Widget _switchRow(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: FyType.text(14, weight: 600, color: c.ink)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FySwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    String en,
    String cn,
    List<Widget> children,
  ) {
    final c = FyColors.of(context);
    return FyPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 14, height: 3, color: c.mark),
              const SizedBox(width: 8),
              FyEyebrow(en),
              const SizedBox(width: 10),
              Text(cn, style: FyType.disp(15, weight: 700, color: c.ink)),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}
