import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../mascot/mascot.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/update_provider.dart';
import '../views/account/account_page.dart';
import '../views/auth/login_page.dart';
import '../views/tickets/tickets_page.dart';
import '../views/tickets/scan_give_page.dart';
import '../views/home/tech_id_card_page.dart';
import '../views/profile/about_page.dart';
import '../views/profile/app_settings_page.dart';
import '../views/profile/settings_page.dart';

/// 我的：身份卡，以及报修、外观、账号、通用四组设置。
///
/// 主题和文字大小在这里直接调；资料、邮箱、通行密钥、设备管理已原生
/// 内嵌（views/account/account_page.dart），不再跳转网页账号中心。
class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final theme = context.watch<ThemeProvider>();
    final version = context.watch<UpdateProvider>().currentVersion;
    final user = auth.user;
    final nickname = user?.nickname.isNotEmpty == true ? user!.nickname : '同学';

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const FyTopBar(en: 'ACCOUNT', title: '我的'),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    Fy.pagePad,
                    Fy.pagePad,
                    Fy.pagePad,
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    FyIn(child: _identity(context, auth, nickname)),
                    const SizedBox(height: 28),
                    FyIn(
                      index: 1,
                      child: FySection(
                        first: true,
                        en: 'REPAIR',
                        cn: '报修',
                        children: [
                          FyActionRow(
                            '历史工单',
                            meta: '已结束的报修',
                            first: true,
                            onTap: () => _requireLogin(
                              context,
                              (_) => const TicketsPage(initialSegment: 1),
                            ),
                          ),
                          FyActionRow(
                            '扫一扫',
                            meta: auth.isTechnician
                                ? '扫码接单 / 登录其他设备'
                                : '扫码登录其他设备',
                            onTap: () => _requireLogin(
                              context,
                              (_) => const ScanGivePage(title: '扫一扫'),
                            ),
                          ),
                          if (auth.isTechnician)
                            FyActionRow(
                              '技术员证',
                              onTap: () =>
                                  pushFyPage(context, const TechIdCardPage()),
                            ),
                        ],
                      ),
                    ),
                    FyIn(
                      index: 2,
                      child: FySection(
                        en: 'APPEARANCE',
                        cn: '外观',
                        children: [
                          _InlineControl(
                            label: '主题',
                            first: true,
                            // 主题切换：web 直接瞬时切换（扩散动画在 web 的
                            // 截图环节不可靠）；原生端走圆圈扩散
                            child: Builder(
                              builder: (segContext) => FySegmented(
                                options: const ['跟随系统', '浅色', '深色'],
                                current: switch (theme.themeMode) {
                                  ThemeMode.light => 1,
                                  ThemeMode.dark => 2,
                                  ThemeMode.system => 0,
                                },
                                onChanged: (i) {
                                  if (kIsWeb) {
                                    theme.setThemeMode(ThemeMode.values[i]);
                                    return;
                                  }
                                  // findRenderObject 可能返回 null（未布局）：
                                  // 兜底直接切主题，动画可以不要
                                  final box =
                                      segContext.findRenderObject()
                                          as RenderBox?;
                                  if (box == null || !box.hasSize) {
                                    theme.setThemeMode(ThemeMode.values[i]);
                                    return;
                                  }
                                  final segment = box.size.width / 3;
                                  final center = box.localToGlobal(
                                    Offset(
                                      segment * (i + 0.5),
                                      box.size.height / 2,
                                    ),
                                  );
                                  fyRevealTheme(
                                    segContext,
                                    center,
                                    () =>
                                        theme.setThemeMode(ThemeMode.values[i]),
                                  );
                                },
                              ),
                            ),
                          ),
                          _InlineControl(
                            label: '文字大小',
                            child: FySegmented(
                              options: ThemeProvider.textScaleLabels,
                              current: theme.textScaleIndex,
                              onChanged: (i) => theme.setTextScale(
                                ThemeProvider.textScales[i],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    FyIn(
                      index: 3,
                      child: FySection(
                        en: 'ACCOUNT',
                        cn: '账号',
                        children: [
                          // 新版定位：触达飞扬全部线上服务的入口。
                          // 资料、头像、手机、邮箱、通行密钥、设备管理统一收口到账号与安全
                          FyActionRow(
                            '账号与安全',
                            meta: '资料 / 头像 / 手机 / 邮箱等',
                            first: true,
                            onTap: () => _requireLogin(
                              context,
                              (_) => const AccountPage(),
                            ),
                          ),
                          if (auth.isTechnician)
                            FyActionRow(
                              '接单意愿设置',
                              meta: '意向 / 上限 / 跨校区',
                              onTap: () => _requireLogin(
                                context,
                                (_) => const SettingsPage(),
                              ),
                            ),
                          if (auth.isLoggedIn && !auth.isJwtAccount)
                            FyActionRow(
                              '升级飞扬账号',
                              meta: '重新登录即可，数据不变',
                              onTap: () =>
                                  pushFyPage(context, const LoginPage()),
                            ),
                          if (auth.isLoggedIn)
                            FyActionRow(
                              '退出登录',
                              danger: true,
                              onTap: () => _logout(context),
                            ),
                        ],
                      ),
                    ),
                    FyIn(
                      index: 4,
                      child: FySection(
                        en: 'GENERAL',
                        cn: '通用',
                        children: [
                          FyActionRow(
                            '软件设置',
                            meta: '开发者选项 / 桌面图标',
                            first: true,
                            onTap: () =>
                                pushFyPage(context, const AppSettingsPage()),
                          ),
                          FyActionRow(
                            '联系客服',
                            meta: auth.isTechnician ? '技术员群联系管理员' : '会员群联系管理员',
                            onTap: () => showFyToast(
                              context,
                              auth.isTechnician
                                  ? '请在技术员群中联系群主或管理员'
                                  : '请在会员群中联系群主或管理员',
                              tone: FyTone.info,
                            ),
                          ),
                          FyActionRow(
                            '关于云上飞扬',
                            onTap: () => pushFyPage(context, const AboutPage()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: FyMono(
                        version.isEmpty
                            ? '// SCU FEIYANG CLUB · FOC'
                            : '// SCU FEIYANG CLUB · FOC · v$version',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 身份卡：方框头像（无头像时显示飞扬 logo）+ 昵称 + 编号 + 角色、校区标签。
  Widget _identity(BuildContext context, AuthProvider auth, String nickname) {
    final c = FyColors.of(context);
    final user = auth.user;
    final avatar = user?.avatarUrl;
    final Widget intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FyEyebrow('FEIYANG ACCOUNT', slash: true),
        const SizedBox(height: 2),
        Text(
          auth.isLoggedIn ? nickname : '未登录',
          style: FyType.disp(22, weight: 700, color: c.ink, height: 1.2),
        ),
        const SizedBox(height: 6),
        FyMono(
          auth.isLoggedIn ? 'UID ${user?.uid ?? ''}' : 'NOT SIGNED IN',
          size: 11,
        ),
        if (auth.isLoggedIn) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (user?.isAdmin == true)
                const FyTag('管理员', tone: FyTone.accent),
              if (user?.isTechnician == true)
                const FyTag('技术员', tone: FyTone.accent),
              if (user?.isAdmin != true && user?.isTechnician != true)
                const FyTag('普通用户', tone: FyTone.neutral),
              if (user?.campus.isNotEmpty == true) FyTag(user!.campus),
            ],
          ),
        ],
      ],
    );
    final Widget face = FyAvatar(
      fallback: nickname,
      square: true,
      logoFallback: true,
      image: avatar != null && avatar.isNotEmpty
          ? CachedNetworkImageProvider(avatar)
          : null,
    );
    void login() => pushFyPage(context, const LoginPage());
    final narrow = MediaQuery.sizeOf(context).width < 420;
    return FyPanel(
      accentEdge: true,
      cut: true,
      // 窄屏放不下并排的头像、文字和登录按钮时，按钮另起一行
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    face,
                    const SizedBox(width: 16),
                    Expanded(child: intro),
                  ],
                ),
                if (!auth.isLoggedIn) ...[
                  const SizedBox(height: 12),
                  FyButton('登录', expand: true, onPressed: login),
                ] else ...[
                  // 登录后占原「登录」按钮的位置；未登录不显示
                  const SizedBox(height: 2),
                  Center(
                    child: MascotInteractive(
                      MascotPose.salute,
                      slot: MascotSlot.me,
                      height: 72,
                      bubbleHeight: 38,
                      semanticLabel: '我的卡片里的飞扬娘，点击互动',
                    ),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                face,
                const SizedBox(width: 16),
                Expanded(child: intro),
                if (!auth.isLoggedIn) ...[
                  const SizedBox(width: 12),
                  FyButton('登录', onPressed: login),
                ] else ...[
                  const SizedBox(width: 8),
                  MascotInteractive(
                    MascotPose.salute,
                    slot: MascotSlot.me,
                    height: 72,
                    bubbleHeight: 38,
                    semanticLabel: '我的卡片里的飞扬娘，点击互动',
                  ),
                ],
              ],
            ),
    );
  }

  /// 需要登录的操作：未登录先去登录页，回来还没登录才提示。
  Future<void> _requireLogin(BuildContext context, WidgetBuilder page) async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      await pushFyPage(context, const LoginPage());
      if (!context.mounted) return;
      if (auth.isLoggedIn) {
        await pushFyPage(context, page(context));
      } else {
        showFyToast(context, '登录后即可使用这个功能');
      }
      return;
    }
    await pushFyPage(context, page(context));
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showFyConfirm(
      context,
      en: 'SIGN OUT',
      title: '退出登录',
      body: '退出后需要重新登录才能接单和查看工单。',
      confirmText: '退出',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;
    showFyToast(context, '已退出登录');
  }
}

/// 设置区里的一行控件：字段名在上，控件占满一行。
class _InlineControl extends StatelessWidget {
  const _InlineControl({
    required this.label,
    required this.child,
    this.first = false,
  });

  final String label;
  final Widget child;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 14, bottom: 14),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: c.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: FyType.text(14, weight: 500, color: c.ink2)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
