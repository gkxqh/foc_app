import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../fy/fy.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';

/// 注册成功后的资料完善引导（2026-09-14 新增）：昵称 + 校区，可跳过。
/// 头像等其他资料稍后在「我的」页补充，此处保持最短路径进 App。
class CompleteProfilePage extends StatefulWidget {
  const CompleteProfilePage({super.key});

  @override
  State<CompleteProfilePage> createState() => _CompleteProfilePageState();
}

class _CompleteProfilePageState extends State<CompleteProfilePage> {
  late final TextEditingController _nicknameController;
  late String _campus;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    _nicknameController = TextEditingController(text: user?.nickname ?? '');
    _campus =
        user != null &&
            user.campus.isNotEmpty &&
            ApiConstants.campuses.contains(user.campus)
        ? user.campus
        : ApiConstants.campuses.first;
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  // 保存或跳过后一路退回首页（登录页、注册页随之出栈，Auth 状态已登录）
  void _finish() {
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  void _save() async {
    final nickname = _nicknameController.text.trim();
    if (nickname.isEmpty) {
      showFyToast(context, '昵称不能为空', tone: FyTone.danger);
      return;
    }

    final auth = context.read<AuthProvider>();
    final current = auth.user;
    if (current == null) {
      _finish();
      return;
    }

    final UserModel updated = current.copyWith(
      nickname: nickname,
      campus: _campus,
    );
    final ok = await auth.updateUserInfo(updated);
    if (!mounted) return;

    if (ok) {
      showFyToast(context, '资料已保存', tone: FyTone.ok);
    } else {
      showFyToast(
        context,
        '保存失败，请稍后可在「我的」页修改',
        tone: FyTone.danger,
      );
    }
    _finish();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final c = FyColors.of(context);
    return FyPage(
      en: 'PROFILE',
      title: '完善资料',
      actions: [
        FyButton('跳过', kind: FyButtonKind.ghost, onPressed: _finish),
      ],
      body: FyBody(
        maxWidth: 480,
        children: [
          Text(
            '欢迎使用云上飞扬',
            style: FyType.disp(26, weight: 700, color: c.ink, height: 1.3),
          ),
          const SizedBox(height: 8),
          Text(
            '昵称和校区会展示在报修工单中，方便技术员联系您（可稍后在「我的」页修改）',
            style: FyType.text(13, color: c.dim, height: 1.6),
          ),
          const SizedBox(height: 28),
          FyField(
            controller: _nicknameController,
            label: '用户昵称',
            hint: '怎么称呼您？',
            maxLength: 20,
            prefix: const Icon(Icons.person_outline),
          ),
          const SizedBox(height: 16),
          FySelect(
            label: '所在校区',
            options: ApiConstants.campuses,
            value: _campus,
            onChanged: (v) => setState(() => _campus = v),
          ),
          const SizedBox(height: 28),
          FyButton(
            '保存并进入',
            large: true,
            expand: true,
            busy: auth.isLoading,
            onPressed: auth.isLoading ? null : _save,
          ),
        ],
      ),
    );
  }
}
