import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import '../../services/account_center_service.dart';
import '../../services/auth_service.dart';
import '../../services/oidc_service.dart';
import '../../services/passkey_service.dart';
import '../auth/login_page.dart';

/// 账号与安全：飞扬账号的原生内嵌页。
///
/// 资料编辑、头像、邮箱绑定、通行密钥管理、登录设备管理都在这里完成，
/// 不再跳转 account.feiyang.ac.cn 网页；App 登录 token 经服务端 Bearer
/// 通道映射到飞扬身份。本机仍是旧版手机号 token 且未关联身份时，服务端
/// 返回 401，页面转为「升级飞扬账号」引导。
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  Map<String, dynamic>? _identity;
  int _passkeyCount = 0;
  bool _loading = true;
  bool _linked = true; // false = 未关联飞扬身份（401）
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final auth = context.read<AuthProvider>();
    // 令牌每次请求现取；遇 401 先让主会话续期再重试（access 仅 15 分钟有效）
    AccountCenterService.instance.bind(
      token: () => auth.authToken,
      refresh: auth.refreshAccessToken,
    );
    final res = await AccountCenterService.instance.summary();
    if (!mounted) return;
    final unauthorized = res['status'] == 'unauthorized';
    setState(() {
      _loading = false;
      if (unauthorized && auth.isJwtAccount == false) {
        // legacy token 未关联身份：升级引导态
        _linked = false;
        _error = res['message']?.toString();
        return;
      }
      // 网络异常 / 暂时无法续期：保持已关联，展示错误并允许下拉重试
      _linked = true;
      if (res['success'] == true) {
        _identity = res['identity'] as Map<String, dynamic>?;
        _passkeyCount = (res['passkey_count'] as num?)?.toInt() ?? 0;
        _error = null;
      } else {
        _error = res['message']?.toString() ?? '加载失败';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'ACCOUNT CENTER',
      title: '账号与安全',
      body: _loading
          ? const FyBody(children: [FySkeleton(height: 120), SizedBox(height: 14), FySkeleton(height: 220)])
          : !_linked
          ? _upgradeBody()
          : FyBody(onRefresh: _reload, children: _body()),
    );
  }

  /// 未关联飞扬身份：升级引导。
  Widget _upgradeBody() {
    return FyBody(
      maxWidth: 720,
      children: [
        const SizedBox(height: 24),
        FyEmpty(
          '本机账号还未关联飞扬账号。',
          subtitle: '飞扬账号是飞扬全部线上服务的统一身份。'
              '退出后用同一手机号重新登录即可升级，工单与维修记录不受影响。',
          action: FyButton(
            '重新登录升级',
            icon: Icons.login,
            onPressed: () => pushFyPage(context, const LoginPage()),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          FyNotice(_error!, tone: FyTone.warn),
        ],
      ],
    );
  }

  List<Widget> _body() {
    final c = FyColors.of(context);
    final id = _identity ?? const {};
    final nickname = (id['nickname'] as String?) ?? '';
    final campus = (id['campus'] as String?) ?? '';
    final email = id['email'] as String?;
    final phoneMasked = (id['phone_masked'] as String?) ?? '';
    final avatarUrl = id['avatar_url'] as String?;
    final role = (id['role'] as String?) ?? 'user';
    final memberSince = (id['member_since'] as String?) ?? '';
    final roleCn = switch (role) {
      'technician' => '技术员',
      'admin' => '管理员',
      _ => '普通用户',
    };

    return [
      // 加载失败（网络异常 / 暂时无法续期）：保留已有关联，提示并支持下拉重试
      if (_error != null) ...[
        FyNotice(_error!, tone: FyTone.warn),
        const SizedBox(height: 14),
      ],
      // 身份卡
      FyPanel(
        cut: true,
        accentEdge: true,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            FyAvatar(
              size: 60,
              square: true,
              logoFallback: true,
              fallback: nickname.isEmpty ? '飞' : nickname,
              image: (avatarUrl != null && avatarUrl.isNotEmpty)
                  ? NetworkImage(avatarUrl)
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nickname.isEmpty ? '未设置昵称' : nickname,
                    style: FyType.disp(19, weight: 700, color: c.ink, height: 1.2),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FyTag(
                        roleCn,
                        tone: role == 'user' ? FyTone.neutral : FyTone.accent,
                      ),
                      if (campus.isNotEmpty) FyTag(campus),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FyMono(
                    '${phoneMasked.isEmpty ? '未绑定手机号' : phoneMasked}'
                    '${memberSince.isEmpty ? '' : ' · $memberSince 加入'}',
                    size: 11,
                    color: c.dim,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),

      // 资料
      FySection(
        en: 'PROFILE',
        cn: '资料',
        first: true,
        children: [
          FyActionRow(
            '昵称 / 校区 / 学号',
            meta: '修改个人资料',
            first: true,
            onTap: _editProfile,
          ),
          FyActionRow(
            '更换头像',
            meta: avatarUrl == null ? '未设置' : '已设置',
            onTap: _changeAvatar,
          ),
          FyActionRow(
            '更换手机号',
            meta: phoneMasked.isEmpty ? '未绑定' : '当前 $phoneMasked',
            onTap: _changePhone,
          ),
        ],
      ),

      // 邮箱
      FySection(
        en: 'EMAIL',
        cn: '邮箱',
        children: [
          FyActionRow(
            email == null ? '绑定邮箱' : '已绑定邮箱',
            meta: email ?? '用于接收维修通知与服务邮件',
            first: true,
            onTap: email == null ? _bindEmail : null,
          ),
        ],
      ),

      // 通行密钥
      FySection(
        en: 'PASSKEYS',
        cn: '通行密钥',
        children: [
          FyActionRow(
            '通行密钥',
            meta: _passkeyCount > 0 ? '已注册 $_passkeyCount 把 · 点按管理' : '未注册 · 点按管理',
            first: true,
            onTap: _managePasskeys,
          ),
        ],
      ),

      // 登录设备
      FySection(
        en: 'DEVICES',
        cn: '登录设备',
        children: [
          FyActionRow(
            '登录设备管理',
            meta: '查看与下线已登录的设备',
            first: true,
            onTap: _manageDevices,
          ),
        ],
      ),

      const SizedBox(height: 24),
      Center(
        child: FyMono('// FEIYANG UNIFIED ACCOUNT · account.feiyang.ac.cn', color: c.dim),
      ),
    ];
  }

  // ─────────────── 资料编辑 ───────────────

  Future<void> _editProfile() async {
    final id = _identity ?? const {};
    final nickCtrl = TextEditingController(text: (id['nickname'] as String?) ?? '');
    final campusCtrl = TextEditingController(text: (id['campus'] as String?) ?? '');
    final studentCtrl = TextEditingController(text: (id['student_no'] as String?) ?? '');
    await showFySheet<void>(
      context,
      en: 'PROFILE',
      title: '修改资料',
      children: [
        FyField(controller: nickCtrl, label: '昵称', hint: '1-64 字'),
        const SizedBox(height: 12),
        FyField(controller: campusCtrl, label: '校区', hint: '江安 / 望江 / 华西'),
        const SizedBox(height: 12),
        FyField(controller: studentCtrl, label: '学号', hint: '选填'),
        const SizedBox(height: 18),
        FyButton(
          '保存',
          large: true,
          expand: true,
          onPressed: () async {
            final navigator = Navigator.of(context);
            final res = await AccountCenterService.instance.updateProfile(<String, dynamic>{
              'nickname': nickCtrl.text.trim(),
              'campus': campusCtrl.text.trim(),
              'student_no': studentCtrl.text.trim(),
            });
            if (!mounted) return;
            navigator.pop();
            if (res['success'] == true) {
              showFyToast(context, '资料已更新', tone: FyTone.ok);
              _reload();
            } else {
              showFyToast(
                context,
                (res['message'] ?? '保存失败').toString(),
                tone: FyTone.danger,
              );
            }
          },
        ),
      ],
    );
  }

  Future<void> _changeAvatar() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 90,
    );
    if (file == null || !mounted) return;
    showFyToast(context, '正在上传头像…');
    final res = await AccountCenterService.instance.uploadAvatar(file);
    if (!mounted) return;
    if (res['success'] == true) {
      showFyToast(context, '头像已更新', tone: FyTone.ok);
      _reload();
    } else {
      showFyToast(
        context,
        (res['message'] ?? '上传失败').toString(),
        tone: FyTone.danger,
      );
    }
  }

  // ─────────────── 更换手机号 ───────────────

  /// 只验证新手机号（用户已登录，身份由登录态确定）：向新号发验证码，再凭验证码完成换绑
  Future<void> _changePhone() async {
    final authService = AuthService();
    final phoneCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    var sent = false;
    var sending = false;
    var busy = false;
    var countdown = 0;
    Timer? timer;
    void startCountdown(void Function() rebuild) {
      countdown = 60;
      rebuild();
      timer?.cancel();
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        countdown--;
        if (countdown <= 0) t.cancel();
        rebuild();
      });
    }

    await showFySheet<void>(
      context,
      en: 'PHONE',
      title: '更换手机号',
      children: [
        StatefulBuilder(
          builder: (context, setSheetState) {
            final validPhone = RegExp(
              r'^1\d{10}$',
            ).hasMatch(phoneCtrl.text.trim());
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(
                  controller: phoneCtrl,
                  label: '新手机号',
                  hint: '11 位手机号',
                  keyboardType: TextInputType.phone,
                  enabled: !sent,
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                // 底对齐：标签在输入框上方，发送按钮只跟输入框本体对齐
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: FyField(
                        controller: codeCtrl,
                        label: '验证码',
                        hint: '6 位数字',
                        keyboardType: TextInputType.number,
                        enabled: sent,
                        onChanged: (_) => setSheetState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FyButton(
                      sending
                          ? '发送中…'
                          : countdown > 0
                          ? '${countdown}s'
                          : (sent ? '重新发送' : '发送验证码'),
                      kind: FyButtonKind.ghost,
                      onPressed: validPhone && countdown == 0 && !sending && !busy
                          ? () async {
                              setSheetState(() => sending = true);
                              final res = await authService.newPhone(
                                phoneCtrl.text.trim(),
                              );
                              if (!context.mounted) return;
                              setSheetState(() => sending = false);
                              if (res.success) {
                                setSheetState(() => sent = true);
                                startCountdown(() => setSheetState(() {}));
                                showFyToast(
                                  context,
                                  '验证码已发送至新手机号',
                                  tone: FyTone.ok,
                                );
                              } else {
                                showFyToast(
                                  context,
                                  res.message ?? '发送失败，请稍后重试',
                                  tone: FyTone.danger,
                                );
                              }
                            }
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                FyButton(
                  busy ? '换绑中…' : '确认换绑',
                  large: true,
                  expand: true,
                  onPressed: sent && codeCtrl.text.trim().length == 6 && !busy
                      ? () async {
                          setSheetState(() => busy = true);
                          final res = await authService.verifyNewPhone(
                            codeCtrl.text.trim(),
                          );
                          if (!context.mounted) return;
                          setSheetState(() => busy = false);
                          if (res.success) {
                            final newPhone = phoneCtrl.text.trim();
                            timer?.cancel();
                            Navigator.pop(context);
                            showFyToast(context, '手机号已更换', tone: FyTone.ok);
                            // 令牌不变：资料、缓存与本机保存的账号改到新号，账号页随后重载
                            final auth = context.read<AuthProvider>();
                            await auth.onPhoneChanged(
                              auth.user?.phone ?? '',
                              newPhone,
                            );
                            if (!context.mounted) return;
                            _reload();
                          } else {
                            showFyToast(
                              context,
                              res.message ?? '验证码错误或已过期',
                              tone: FyTone.danger,
                            );
                          }
                        }
                      : null,
                ),
              ],
            );
          },
        ),
      ],
    );
    timer?.cancel();
  }

  // ─────────────── 邮箱绑定 ───────────────

  Future<void> _bindEmail() async {
    final emailCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    var sent = false;
    var sending = false;
    var busy = false;
    await showFySheet<void>(
      context,
      en: 'EMAIL',
      title: '绑定邮箱',
      children: [
        StatefulBuilder(
          builder: (context, setSheetState) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FyField(
                controller: emailCtrl,
                label: '邮箱',
                hint: '用于接收验证码与服务邮件',
                keyboardType: TextInputType.emailAddress,
                enabled: !sent,
                onChanged: (_) => setSheetState(() {}),
              ),
              const SizedBox(height: 12),
              // 底对齐：标签在输入框上方，发送按钮只跟输入框本体对齐
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: FyField(
                      controller: codeCtrl,
                      label: '验证码',
                      hint: '6 位数字',
                      keyboardType: TextInputType.number,
                      enabled: sent,
                      onChanged: (_) => setSheetState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FyButton(
                    sending ? '发送中…' : '发送验证码',
                    kind: FyButtonKind.ghost,
                    onPressed: emailCtrl.text.contains('@') && !sending && !busy
                        ? () async {
                            setSheetState(() => sending = true);
                            final res = await AccountCenterService.instance
                                .emailSend(emailCtrl.text.trim());
                            if (!context.mounted) return;
                            setSheetState(() => sending = false);
                            if (res['success'] == true) {
                              setSheetState(() => sent = true);
                              showFyToast(context, '验证码已发送，请查收邮箱', tone: FyTone.ok);
                            } else {
                              showFyToast(
                                context,
                                (res['message'] ?? '发送失败').toString(),
                                tone: FyTone.danger,
                              );
                            }
                          }
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FyButton(
                busy ? '绑定中…' : '绑定',
                large: true,
                expand: true,
                onPressed: sent && codeCtrl.text.trim().length == 6 && !busy
                    ? () async {
                        setSheetState(() => busy = true);
                        final res = await AccountCenterService.instance.emailBind(
                          emailCtrl.text.trim(),
                          codeCtrl.text.trim(),
                        );
                        if (!context.mounted) return;
                        setSheetState(() => busy = false);
                        if (res['success'] == true) {
                          Navigator.pop(context);
                          showFyToast(context, '邮箱已绑定', tone: FyTone.ok);
                          _reload();
                        } else {
                          showFyToast(
                            context,
                            (res['message'] ?? '绑定失败').toString(),
                            tone: FyTone.danger,
                          );
                        }
                      }
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────── 通行密钥 ───────────────

  Future<void> _managePasskeys() async {
    showFyToast(context, '正在读取通行密钥…');
    final res = await AccountCenterService.instance.passkeys();
    if (!mounted) return;
    if (res['success'] != true) {
      showFyToast(context, (res['message'] ?? '读取失败').toString(), tone: FyTone.danger);
      return;
    }
    final list = (res['passkeys'] as List?) ?? const [];
    final canRegisterHere = PasskeyService.instance.isSupportedOnDevice;
    await showFySheet<void>(
      context,
      en: 'PASSKEYS',
      title: '通行密钥',
      children: [
        if (canRegisterHere) ...[
          FyButton(
            '新增通行密钥',
            kind: FyButtonKind.ghost,
            expand: true,
            onPressed: () {
              Navigator.pop(context);
              _registerPasskeyFlow();
            },
          ),
          const SizedBox(height: 10),
        ],
        if (list.isEmpty)
          FyEmpty(
            '还没有注册通行密钥。',
            subtitle: canRegisterHere
                ? '注册后可用本机生物识别免密登录飞扬账号'
                : '新增通行密钥请到 account.feiyang.ac.cn 网页端完成',
          )
        else
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                for (var i = 0; i < list.length; i++)
                  _passkeyRow(list[i], first: i == 0),
              ],
            ),
          ),
        if (list.isNotEmpty) ...[
          const SizedBox(height: 10),
          FyNotice(
            canRegisterHere
                ? '同一把通行密钥在 App 与网页端通用（飞扬账号 · feiyang.ac.cn）。'
                : '新增通行密钥需要平台安全验证，请到 account.feiyang.ac.cn 网页端完成。',
            tone: FyTone.neutral,
          ),
        ],
      ],
    );
  }

  /// App 内直接注册：输名称 → Credential Manager 生物识别创建 → 服务端入账。
  /// 用户在系统验证面板取消 = 静默返回，不打断页面。
  Future<void> _registerPasskeyFlow() async {
    if (!PasskeyService.instance.isSupportedOnDevice) return;
    final nameCtrl = TextEditingController(text: '我的安卓设备');
    var busy = false;
    await showFySheet<void>(
      context,
      en: 'NEW PASSKEY',
      title: '新增通行密钥',
      children: [
        StatefulBuilder(
          builder: (sheetContext, setSheetState) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FyMono('// 创建后本机生物识别可直接登录飞扬账号', size: 11),
              const SizedBox(height: 12),
              FyField(
                controller: nameCtrl,
                label: '密钥名称',
                hint: '便于辨认，如：小米 14 · 指纹',
                maxLength: 64,
                enabled: !busy,
                onChanged: (_) => setSheetState(() {}),
              ),
              const SizedBox(height: 18),
              FyButton(
                busy ? '创建中…' : '开始创建',
                large: true,
                expand: true,
                busy: busy,
                onPressed: busy || nameCtrl.text.trim().isEmpty
                    ? null
                    : () async {
                        setSheetState(() => busy = true);
                        showFyToast(sheetContext, '请按系统提示完成生物识别验证…');
                        try {
                          await PasskeyService.instance.register(
                            name: nameCtrl.text.trim(),
                          );
                          if (!sheetContext.mounted) return;
                          Navigator.pop(sheetContext);
                          if (!mounted) return;
                          showFyToast(context, '通行密钥已创建', tone: FyTone.ok);
                          _reload();
                        } on PasskeyCancelledException {
                          if (sheetContext.mounted) {
                            setSheetState(() => busy = false);
                          }
                        } on PasskeyFlowException catch (e) {
                          if (sheetContext.mounted) {
                            setSheetState(() => busy = false);
                            showFyToast(sheetContext, e.message, tone: FyTone.danger);
                          }
                        } on OidcException catch (e) {
                          if (sheetContext.mounted) {
                            setSheetState(() => busy = false);
                            showFyToast(sheetContext, e.message, tone: FyTone.danger);
                          }
                        } catch (e) {
                          if (sheetContext.mounted) {
                            setSheetState(() => busy = false);
                            showFyToast(sheetContext, '注册失败：$e', tone: FyTone.danger);
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _passkeyRow(Map<String, dynamic> pk, {required bool first}) {
    final name = (pk['name'] as String?) ?? '通行密钥';
    final lastUsed = (pk['last_used_at'] as String?) ?? '';
    final id = (pk['id'] as num).toInt();
    return FyActionRow(
      name,
      meta: lastUsed.isEmpty ? null : '最近使用 $lastUsed',
      first: first,
      onTap: () async {
        final ok = await showFyConfirm(
          context,
          en: 'DELETE',
          title: '删除通行密钥',
          body: '删除「$name」后，用这把密钥的设备将无法登录飞扬账号。',
          confirmText: '删除',
          danger: true,
        );
        if (!ok || !mounted) return;
        final res = await AccountCenterService.instance.passkeyDelete(id);
        if (!mounted) return;
        if (res['success'] == true) {
          Navigator.pop(context);
          showFyToast(context, '已删除', tone: FyTone.ok);
          _reload();
        } else {
          showFyToast(context, (res['message'] ?? '删除失败').toString(), tone: FyTone.danger);
        }
      },
    );
  }

  // ─────────────── 登录设备 ───────────────

  Future<void> _manageDevices() async {
    showFyToast(context, '正在读取设备列表…');
    final res = await AccountCenterService.instance.sessions();
    if (!mounted) return;
    if (res['success'] != true) {
      showFyToast(context, (res['message'] ?? '读取失败').toString(), tone: FyTone.danger);
      return;
    }
    final list = (res['sessions'] as List?) ?? const [];
    await showFySheet<void>(
      context,
      en: 'DEVICES',
      title: '登录设备',
      children: [
        if (list.isEmpty)
          const FyEmpty('没有其他登录设备。')
        else ...[
          FyPanel(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                for (var i = 0; i < list.length; i++)
                  FyActionRow(
                    (list[i]['device'] as String?) ?? '未知设备',
                    meta:
                        '${list[i]['current'] == true ? '当前设备 · ' : ''}'
                        '${(list[i]['auth'] as String?) ?? ''} · ${(list[i]['ip'] as String?) ?? ''} · '
                        '最近活跃 ${(list[i]['last_used'] as String?) ?? ''}',
                    danger: list[i]['current'] != true,
                    first: i == 0,
                    onTap: list[i]['current'] == true
                        ? null
                        : () => _revokeDevice((list[i]['id'] as String?) ?? ''),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FyButton(
            '下线全部设备',
            kind: FyButtonKind.danger,
            expand: true,
            onPressed: _revokeAllDevices,
          ),
        ],
      ],
    );
  }

  Future<void> _revokeDevice(String id) async {
    if (id.isEmpty) return;
    final ok = await showFyConfirm(
      context,
      en: 'SIGN OUT DEVICE',
      title: '下线设备',
      body: '该设备将退出飞扬账号，需要重新登录。',
      confirmText: '下线',
      danger: true,
    );
    if (!ok || !mounted) return;
    final res = await AccountCenterService.instance.sessionRevoke(id);
    if (!mounted) return;
    if (res['success'] == true) {
      Navigator.pop(context);
      showFyToast(context, '设备已下线', tone: FyTone.ok);
    } else {
      showFyToast(context, (res['message'] ?? '操作失败').toString(), tone: FyTone.danger);
    }
  }

  Future<void> _revokeAllDevices() async {
    final ok = await showFyConfirm(
      context,
      en: 'SIGN OUT ALL',
      title: '下线全部设备',
      body: '所有已登录设备（包括本机的网页会话）都会退出飞扬账号，需要重新登录。',
      confirmText: '全部下线',
      danger: true,
    );
    if (!ok || !mounted) return;
    final res = await AccountCenterService.instance.sessionsRevokeAll();
    if (!mounted) return;
    if (res['success'] == true) {
      Navigator.pop(context);
      showFyToast(context, '已下线全部设备', tone: FyTone.ok);
    } else {
      showFyToast(context, (res['message'] ?? '操作失败').toString(), tone: FyTone.danger);
    }
  }
}
