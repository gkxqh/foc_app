import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/layout/window_class.dart';
import 'fy/fy.dart';
import 'providers/auth_provider.dart';
import 'providers/config_provider.dart';
import 'providers/dev_options_provider.dart';
import 'providers/overhaul_provider.dart';
import 'providers/plaza_provider.dart';
import 'providers/ticket_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/update_provider.dart';
import 'services/widget_link_service.dart';
import 'services/wiki_deep_link.dart';
import 'views/splash/launch_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 全局 edge-to-edge：内容延伸到系统栏之后（系统栏透明）。
  // Android 15+ 本就会强制该行为，显式开启让 Android 14 及以下表现一致，
  // 页面 inset 由 SafeArea 统一消费。
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(FySystemUi.light);

  final authProvider = AuthProvider();
  await authProvider.initialize();
  // 使用中 token 失效被登出时给出可见反馈，避免"突然回到未登录态"无解释
  authProvider.onSessionExpiredHint = () {
    rootScaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('登录已过期，请重新登录'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  };

  final themeProvider = ThemeProvider();
  await themeProvider.load();

  // 大修模块：启动恢复凭据并静默重登（工作台大修面板显隐依赖探测结果）
  final overhaulProvider = OverhaulProvider();
  // 主账号登出或切换时，大修的技术员会话必须跟着失效
  authProvider.onMainAccountChanged = overhaulProvider.onMainAccountChanged;
  unawaited(overhaulProvider.restoreSession());

  runApp(
    FeiyangApp(
      authProvider: authProvider,
      themeProvider: themeProvider,
      overhaulProvider: overhaulProvider,
    ),
  );
}

/// 全局 SnackBar 入口：与页面级 ScaffoldMessenger 解耦，
/// 供 401 登出等无页面上下文的场景使用。
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

class FeiyangApp extends StatefulWidget {
  final AuthProvider? authProvider;
  final ThemeProvider? themeProvider;
  final OverhaulProvider? overhaulProvider;

  const FeiyangApp({
    super.key,
    this.authProvider,
    this.themeProvider,
    this.overhaulProvider,
  });

  @override
  State<FeiyangApp> createState() => _FeiyangAppState();
}

class _FeiyangAppState extends State<FeiyangApp> {
  @override
  void initState() {
    super.initState();
    // 桌面小组件点击回跳：冷启动落点登记 + 热点击订阅
    WidgetLinkService.init();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: widget.authProvider ?? AuthProvider(),
        ),
        ChangeNotifierProvider.value(
          value: widget.themeProvider ?? ThemeProvider(),
        ),
        ChangeNotifierProvider(create: (_) => ConfigProvider()),
        ChangeNotifierProvider(create: (_) => TicketProvider()),
        ChangeNotifierProvider(create: (_) => PlazaProvider()),
        // 飞扬大修（独立站点会话；启动时已在 main() 恢复凭据）
        ChangeNotifierProvider.value(
          value: widget.overhaulProvider ?? OverhaulProvider(),
        ),
        // 开发者选项：异步读取本地偏好，读取前为默认关闭态
        ChangeNotifierProvider(create: (_) => DevOptionsProvider()..load()),
        ChangeNotifierProvider(create: (_) => UpdateProvider()),
      ],
      // Consumer 必须位于 MultiProvider 内部：订阅主题偏好变化，
      // 保证切换深色模式/文字大小时 MaterialApp 立即重建生效
      child: Consumer<ThemeProvider>(
        builder: (context, theme, child) {
          return MaterialApp(
            title: '云上飞扬',
            debugShowCheckedModeBanner: false,
            // 小组件深链统一经此 key 跳转（WidgetLinkService）
            navigatorKey: WidgetLinkService.navigatorKey,
            navigatorObservers: [wikiRouteObserver],
            // 全局 SnackBar：401 登出提示在无页面上下文时也能弹出
            scaffoldMessengerKey: rootScaffoldMessengerKey,
            theme: FyTheme.light(),
            darkTheme: FyTheme.dark(),
            themeMode: theme.themeMode,
            builder: (context, child) {
              // 底色与方格底纹铺在最底层：所有页面的 Scaffold 背景透明，
              // 露出这一层（包括还没迁到设计系统的旧页面）。
              // RepaintBoundary：主题切换的圆圈扩散动画在这里截取旧界面。
              return RepaintBoundary(
                key: appRepaintBoundaryKey,
                child: ColoredBox(
                  color: FyColors.of(context).paper,
                  child: FyGround(
                    // 兜底 Material：TicketsPage 等少数页面没有自己的 Scaffold，
                    // 其中的 Text 会掉进 DefaultTextStyle.fallback（Flutter 的
                    // 「缺 Material」警告样式：红色 + 双黄下划线）。FyType 只
                    // 覆盖字号颜色不覆盖 decoration，双黄线会透出来贴在每段
                    // 文字下面。这里用透明 Material 统一重置环境文字样式。
                    child: Material(
                      type: MaterialType.transparency,
                      child: MediaQuery(
                        // 全局文字缩放（我的 → 外观）；
                        // 布局覆盖（开发者选项）挂在 Navigator 之上，所有路由的断点函数统一受控
                        data: MediaQuery.of(context).copyWith(
                          textScaler: TextScaler.linear(theme.textScale),
                        ),
                        child: Consumer<DevOptionsProvider>(
                          builder: (_, dev, inner) =>
                              LayoutOverride(mode: dev.layoutMode, child: inner!),
                          child: child!,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            home: child,
          );
        },
        child: const LaunchGate(),
      ),
    );
  }
}
