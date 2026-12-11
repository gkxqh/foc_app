import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../fy/fy.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';

/// 个人设置：资料编辑（头像 / 昵称 / 校区）与技术员接单意愿。
///
/// 邮箱（迁往「账号与安全」）、更换手机号、注销账号、退出登录
/// 已不在本页；联系客服仅提示到群内找管理员。宽屏（≥720）时分区卡
/// 排成两列，窄屏单列。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late TextEditingController _nicknameController;
  String _nicknameInitialValue = ''; // 云端昵称基线，用于判断用户是否编辑过
  late String _campus;
  late int _wantsIndex; // 接单意向在 _wantsLetters 中的下标
  late bool _canDuo;
  late int _maxConcurrent; // 同时接单上限（服务端限 1-10）
  String _avatarUrl = '';
  bool _isUploadingAvatar = false;
  bool _isSaving = false;

  final List<String> _wantsLetters = ['a', 'b', 'c', 'd', 'e'];
  final Map<String, String> _wantsLabels = {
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
    final user = context.read<AuthProvider>().user ?? UserModel();
    _applyUser(user);
    // 进入页面时从云端重新拉取：设置可能在其他设备（如小程序）上被修改过
    _syncFromRemote();
  }

  void _applyUser(UserModel user) {
    _nicknameInitialValue = user.nickname;
    _nicknameController = TextEditingController(text: user.nickname);
    _campus =
        user.campus.isNotEmpty && ApiConstants.campuses.contains(user.campus)
        ? user.campus
        : ApiConstants.campuses.first;

    final wantsLetter = user.wants ?? 'c';
    final idx = _wantsLetters.indexOf(wantsLetter);
    _wantsIndex = idx != -1 ? idx : 2;

    _canDuo = user.canDuo == 1;
    _maxConcurrent = user.maxConcurrent.clamp(1, 10);
    _avatarUrl = user.avatarUrl;
  }

  /// 从服务端同步最新资料。昵称仅在用户尚未编辑时回填，避免冲掉正在输入的内容。
  Future<void> _syncFromRemote() async {
    try {
      await context.read<AuthProvider>().refreshUserInfo();
    } catch (_) {
      return; // 网络失败时保留本地快照
    }
    if (!mounted) return;
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    setState(() {
      if (_nicknameController.text == _nicknameInitialValue) {
        _nicknameController.text = user.nickname;
      }
      _nicknameInitialValue = user.nickname;
      if (user.campus.isNotEmpty &&
          ApiConstants.campuses.contains(user.campus)) {
        _campus = user.campus;
      }
      final wantsLetter = user.wants ?? 'c';
      final idx = _wantsLetters.indexOf(wantsLetter);
      if (idx != -1) _wantsIndex = idx;
      _canDuo = user.canDuo == 1;
      _maxConcurrent = user.maxConcurrent.clamp(1, 10);
      if (user.avatarUrl.isNotEmpty) _avatarUrl = user.avatarUrl;
    });
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final XFile? picked;
    try {
      picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
    } catch (_) {
      // 相册权限被拒等场景：image_picker 会抛出异常而非返回 null
      if (!mounted) return;
      showFyToast(context, '无法打开相册，请检查相册权限设置', tone: FyTone.danger);
      return;
    }
    if (picked == null) return;

    setState(() => _isUploadingAvatar = true);
    final res = await ApiClient().uploadImage(picked);

    if (!mounted) return;
    setState(() => _isUploadingAvatar = false);

    if (res.success && res.data != null) {
      setState(() => _avatarUrl = res.data!);
      showFyToast(context, '头像上传成功，请保存设置', tone: FyTone.ok);
    } else {
      showFyToast(context, res.message ?? '头像上传失败', tone: FyTone.danger);
    }
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;
    final auth = context.read<AuthProvider>();
    final currentUser = auth.user;
    if (currentUser == null) return;

    final updatedUser = currentUser.copyWith(
      nickname: _nicknameController.text.trim(),
      campus: _campus,
      avatarUrl: _avatarUrl,
    );

    setState(() => _isSaving = true);
    final okProfile = await auth.updateUserInfo(updatedUser);

    bool okTech = true;
    if (currentUser.isTechnician) {
      final wantsLetter = _wantsLetters[_wantsIndex];
      okTech = await auth.updateTechSettings(
        wants: wantsLetter,
        canDuo: _canDuo ? 1 : 0,
        maxConcurrent: _maxConcurrent,
      );
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (okProfile && okTech) {
      showFyToast(context, '个人资料更新成功！', tone: FyTone.ok);
      Navigator.pop(context);
    } else if (okProfile && !okTech) {
      showFyToast(context, '个人资料已保存，但技术员设置保存失败，请重试', tone: FyTone.warn);
    } else {
      showFyToast(context, '保存失败，请稍后重试', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isTech = auth.isTechnician;

    return FyPage(
      en: 'SETTINGS',
      title: '个人设置',
      body: FyBody(
        maxWidth: 860,
        children: [
          ..._layoutCards(context, [
            _card(context, 'PROFILE', '资料编辑', _profileChildren(context)),
            if (isTech)
              _card(
                context,
                'TECH PREF',
                '技术员接单意愿',
                _techChildren(context),
              ),
          ]),
          const SizedBox(height: 18),
          // 资料与技术员设置一起保存，按钮放在两列网格之后占满整行
          FyButton(
            '保存修改',
            large: true,
            expand: true,
            busy: _isSaving,
            onPressed: _isSaving ? null : _saveSettings,
          ),
          const SizedBox(height: 14),
          // 页尾：联系客服（原「联系客服」行的延续）
          _card(context, 'SUPPORT', '联系客服', [
            FyActionRow(
              '需要帮助？',
              meta: isTech ? '请在技术员群中联系群主或管理员' : '请在会员群中联系群主或管理员',
              first: true,
              onTap: () => showFyToast(
                context,
                '请在技术员群中联系群主或管理员',
                tone: FyTone.info,
              ),
            ),
          ]),
          const SizedBox(height: 24),
          const Center(child: FyMono('// SCU FEIYANG CLUB · FOC')),
        ],
      ),
    );
  }

  // ─────────────── 各分区内容 ───────────────

  List<Widget> _profileChildren(BuildContext context) {
    final c = FyColors.of(context);
    return [
      Row(
        children: [
          _avatar(context),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '头像',
                  style: FyType.text(14, weight: 600, color: c.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  '点击更换头像',
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      FyField(controller: _nicknameController, label: '用户昵称'),
      const SizedBox(height: 16),
      FySelect(
        label: '所在校区',
        options: ApiConstants.campuses,
        value: _campus,
        onChanged: (v) => setState(() => _campus = v),
      ),
    ];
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

  // ─────────────── 通用部件 ───────────────

  /// 头像：方框（设计系统的「我的」同款），上传中盖一层斜线纹进度。
  Widget _avatar(BuildContext context) {
    final c = FyColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _isUploadingAvatar ? null : _pickAvatar,
      child: Stack(
        children: [
          FyAvatar(
            size: 72,
            square: true,
            logoFallback: true,
            fallback: _nicknameController.text.trim(),
            image: _avatarUrl.isNotEmpty
                ? CachedNetworkImageProvider(_avatarUrl)
                : null,
          ),
          if (_isUploadingAvatar)
            Positioned.fill(
              child: ColoredBox(
                color: c.paper.withValues(alpha: 0.6),
                child: const Padding(
                  padding: EdgeInsets.all(22),
                  child: FyProgress(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 开关行：标题 + 说明在左，开关在右。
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

  /// 分区卡：面板 + 黄色短杠眉标标题。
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

  /// 宽屏（≥720）两列网格，窄屏单列。
  List<Widget> _layoutCards(BuildContext context, List<Widget> cards) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final out = <Widget>[];
    if (!wide) {
      for (var i = 0; i < cards.length; i++) {
        if (i > 0) out.add(const SizedBox(height: 14));
        out.add(cards[i]);
      }
      return out;
    }
    for (var i = 0; i < cards.length; i += 2) {
      if (i > 0) out.add(const SizedBox(height: 14));
      final second = i + 1 < cards.length ? cards[i + 1] : null;
      out.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[i]),
            if (second != null) ...[
              const SizedBox(width: 14),
              Expanded(child: second),
            ],
          ],
        ),
      );
    }
    return out;
  }
}
