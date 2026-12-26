import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import 'complete_profile_page.dart';
import 'privacy_consent.dart';

/// 新用户手机号注册页（2026-09-14 新增）：手机号 + 短信验证码直接注册，
/// 无需前往微信小程序。注册即登录（服务端 phoneregister 签发 30 天 token），
/// 之后引导完善昵称/校区（CompleteProfilePage，可跳过）。
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  // 短信验证码常需跨应用取：一键粘贴并校验 4-6 位数字
  Future<void> _pasteCode() async {
    final data = await Clipboard.getData('text/plain');
    if (!mounted) return;
    final code = data?.text?.trim() ?? '';
    if (RegExp(r'^\d{4,6}$').hasMatch(code)) {
      _codeController.text = code;
    } else {
      showFyToast(context, '剪贴板中没有可用的验证码', tone: FyTone.warn);
    }
  }

  void _sendCode() async {
    final phone = _phoneController.text.trim();
    // 长度 + 纯数字双重校验，防止含非数字字符的输入透传到服务端
    if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
      showFyToast(context, '请输入正确的11位手机号码', tone: FyTone.danger);
      return;
    }

    final auth = context.read<AuthProvider>();
    // 已注册手机号服务端直接拒绝（already_registered），此处只处理发码成功
    final res = await auth.sendRegisterSmsCode(phone);

    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '验证码已发送，请注意查收', tone: FyTone.ok);
    } else {
      showFyToast(context, res.message ?? '验证码发送失败', tone: FyTone.danger);
    }
  }

  void _register() async {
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

    if (!await ensurePrivacyAgreed(context)) return;
    if (!mounted) return;

    final auth = context.read<AuthProvider>();
    final res = await auth.registerAndLogin(phone, code);
    if (!mounted) return;

    if (res.success) {
      showFyToast(context, '注册成功！', tone: FyTone.ok);
      // 完善资料后逐级返回登录页与原调用页；跳过也在该页内完成
      await pushFyPage<void>(context, const CompleteProfilePage());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } else if (res.raw?['status'] == 'already_registered') {
      showFyToast(context, '该手机号已注册，请返回直接登录', tone: FyTone.warn);
    } else {
      showFyToast(
        context,
        res.message ?? '验证码错误或注册失败',
        tone: FyTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final c = FyColors.of(context);

    return FyPage(
      en: 'REGISTER',
      title: '新用户注册',
      body: FyBody(
        maxWidth: 480,
        children: [
          const FyBrand(
            eyebrow: 'FEIYANG',
            en: 'CREATE ACCOUNT',
            zh: '创建云上飞扬账号',
            size: 26,
          ),
          const SizedBox(height: 8),
          Text(
            '注册后即可报修，账号与微信小程序互通',
            style: FyType.text(13, color: c.dim, height: 1.6),
          ),
          const SizedBox(height: 28),
          FyField(
            controller: _phoneController,
            label: '手机号码',
            hint: '请输入手机号',
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            prefix: const Icon(Icons.phone_android),
          ),
          const SizedBox(height: 16),
          // 底对齐：标签在输入框上方，发送按钮只跟输入框本体对齐
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FyField(
                  controller: _codeController,
                  label: '短信验证码',
                  keyboardType: TextInputType.number,
                  prefix: FyIconButton(
                    icon: Icons.content_paste,
                    size: 18,
                    label: '粘贴验证码',
                    onTap: _pasteCode,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FyButton(
                auth.isCountingDown ? '${auth.countdown}s' : '发送',
                kind: FyButtonKind.ghost,
                onPressed: auth.isCountingDown ? null : _sendCode,
              ),
            ],
          ),
          const SizedBox(height: 28),
          FyButton(
            '注册并登录',
            large: true,
            expand: true,
            busy: auth.isLoading,
            onPressed: auth.isLoading ? null : _register,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('已有账号？', style: FyType.text(13, color: c.dim)),
              FyButton(
                '返回登录',
                kind: FyButtonKind.ghost,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
