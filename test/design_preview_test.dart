// 设计预览：把新界面渲染成图片，开发时用来肉眼检查深浅两套主题和各种尺寸。
//
// 默认跳过，不影响常规测试。渲染命令（图片输出到 build/design_preview/）：
//   flutter test test/design_preview_test.dart --dart-define=FY_PREVIEW=true --update-goldens
//
// 图标字体和中文黑体都要自己登记，否则测试引擎会用方块字代替；
// 中文取本机系统字体，找不到时中文显示成方块，版式仍然可查。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/fy/fy.dart';
import 'package:foc_app/models/ticket_model.dart';
import 'package:foc_app/models/user_model.dart';
import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/providers/config_provider.dart';
import 'package:foc_app/providers/dev_options_provider.dart';
import 'package:foc_app/providers/overhaul_provider.dart';
import 'package:foc_app/providers/plaza_provider.dart';
import 'package:foc_app/providers/theme_provider.dart';
import 'package:foc_app/providers/ticket_provider.dart';
import 'package:foc_app/providers/update_provider.dart';
import 'package:foc_app/shell/home_shell.dart';
import 'package:foc_app/views/activity/activity_page.dart';
import 'package:foc_app/views/auth/login_page.dart';
import 'package:foc_app/views/profile/about_page.dart';
import 'package:foc_app/views/profile/settings_page.dart';
import 'package:foc_app/views/tickets/repair_terms_page.dart';
import 'package:foc_app/views/tickets/tickets_page.dart';
import 'package:foc_app/views/tickets/ticket_detail_page.dart';
import 'package:foc_app/views/tickets/announcement_page.dart';
import 'package:foc_app/views/tickets/annual_summary_page.dart';
import 'package:foc_app/views/tickets/give_order_page.dart';
import 'package:foc_app/views/tickets/submit_ticket_page.dart';
import 'package:foc_app/views/tickets/claim_plaza_page.dart';
import 'package:foc_app/views/toolbox/toolbox_page.dart';

void main() {
  const preview = bool.fromEnvironment('FY_PREVIEW');
  final skip = !preview;

  // 默认跳过时不加载字体，不拖慢常规测试
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    if (!preview) return;
    await _loadFonts();
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Size logical, {
    required ThemeMode mode,
    bool technician = false,
    int tab = 0,
    bool login = false,
    bool signedIn = true,
    Widget? page,
    bool savedAccounts = false,
    Future<void> Function(WidgetTester tester)? prepare,
  }) async {
    if (savedAccounts) _mockSavedAccounts();

    tester.view.physicalSize = logical * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final base = mode == ThemeMode.dark ? FyTheme.dark() : FyTheme.light();
    final theme = ThemeProvider()..setThemeMode(mode);
    final auth = AuthProvider()
      ..setUserForTest(
        signedIn
            ? UserModel(
                uid: '30126',
                id: '30126',
                role: technician ? 'technician' : 'user',
                nickname: '林晚',
                campus: '江安',
                phone: '13800001234',
              )
            : null,
      );

    final directory = Directory(
      '${Directory.current.path}/build/design_preview',
    );
    if (!directory.existsSync()) directory.createSync(recursive: true);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ChangeNotifierProvider<ConfigProvider>(
            create: (_) => ConfigProvider(),
          ),
          ChangeNotifierProvider<TicketProvider>(create: (_) => _Tickets()),
          ChangeNotifierProvider<PlazaProvider>(create: (_) => _Plaza()),
          ChangeNotifierProvider<OverhaulProvider>(
            create: (_) => _Overhaul(signedInAsTech: technician),
          ),
          ChangeNotifierProvider<DevOptionsProvider>(
            create: (_) => DevOptionsProvider(),
          ),
          ChangeNotifierProvider<UpdateProvider>(create: (_) => _Update()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          // 测试引擎的默认字体是方块字，而正文字样靠系统默认字体：
          // 预览时把主题默认字体指到登记的中文字体上
          theme: base.copyWith(
            textTheme: base.textTheme.apply(fontFamily: _cjkFont),
          ),
          themeMode: mode,
          builder: (context, child) => ColoredBox(
            color: FyColors.of(context).paper,
            child: FyGround(child: child!),
          ),
          // 直接注入的页面（旧页面/新 hub）外面包一层 Scaffold：
          // 它们本身不是 Scaffold，需要 Material 祖先提供默认文字样式
          home: page != null
              ? Scaffold(body: page)
              : (login ? const LoginPage() : HomeShell(initialIndex: tab)),
        ),
      ),
    );
    // 等入场动效（最长 600ms 的数字落定）走完
    await tester.pump(const Duration(milliseconds: 1600));
    await prepare?.call(tester);
    await tester.pump(const Duration(milliseconds: 800));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(Uri.file('${directory.path}/$name.png')),
    );
  }

  final screens = <String, int Function()>{
    'workbench': () => 0,
    'services': () => 1,
    'me': () => 2,
  };

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    final name = mode.name;
    for (final screen in screens.entries) {
      testWidgets('$screen.key $name', (tester) async {
        await shoot(
          tester,
          '${screen.key}_$name',
          const Size(390, 844),
          mode: mode,
          technician: true,
          tab: screen.value(),
        );
      }, skip: skip);
    }
  }

  testWidgets('login dark', (tester) async {
    await shoot(
      tester,
      'login_dark',
      const Size(390, 844),
      mode: ThemeMode.dark,
      login: true,
    );
  }, skip: skip);

  testWidgets('login other methods dark', (tester) async {
    await shoot(
      tester,
      'login_others_dark',
      const Size(390, 844),
      mode: ThemeMode.dark,
      login: true,
      savedAccounts: true,
      prepare: (tester) async {
        await tester.tap(find.text('其他方式'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('短信验证码登录'));
      },
    );
  }, skip: skip);

  testWidgets('signed out light', (tester) async {
    await shoot(
      tester,
      'workbench_signedout_light',
      const Size(390, 844),
      mode: ThemeMode.light,
      signedIn: false,
    );
  }, skip: skip);

  testWidgets('wide dark', (tester) async {
    await shoot(
      tester,
      'workbench_wide_dark',
      const Size(1280, 800),
      mode: ThemeMode.dark,
      technician: true,
    );
  }, skip: skip);

  testWidgets('type specimen dark', (tester) async {
    await shoot(
      tester,
      'type_dark',
      const Size(390, 260),
      mode: ThemeMode.dark,
      page: const _Specimen(),
    );
  }, skip: skip);

  testWidgets('fold cover light', (tester) async {
    await shoot(
      tester,
      'me_foldcover_light',
      const Size(280, 653),
      mode: ThemeMode.light,
      tab: 2,
    );
  }, skip: skip);
  // 整页预览：登录后的主要页面（均已迁入设计系统），深浅主题各来一张。
  final pages = <String, WidgetBuilder>{
    'home': (_) => const TicketsPage(),
    'ticket_detail': (_) => TicketDetailPage(ticket: _tickets().first),
    'ticket_detail_conf': (_) => TicketDetailPage(
      ticket: _tickets().firstWhere((t) => t.repairStatus == 'UserConfirming'),
    ),
    'repair_terms': (_) => const RepairTermsPage(),
    'plaza': (_) => const ClaimPlazaPage(),
    'submit': (_) => const SubmitTicketPage(),
    'give_order': (_) => const GiveOrderPage(transcodeToShare: '3412483920'),
    'annual': (_) => const AnnualSummaryPage(),
    'announcement': (_) =>
        const AnnouncementPage(body: '**【最新公告】**\n\n12 月 20 日江安校区集中维修，欢迎带机前来。'),
    'settings': (_) => const SettingsPage(),
    'history': (_) => const TicketsPage(initialSegment: 1),
    'toolbox': (_) => const ToolboxPage(),
    'activity': (_) => const ActivityPage(),
    'about': (_) => const AboutPage(),
  };
  for (final entry in pages.entries) {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      testWidgets('page ${entry.key} ${mode.name}', (tester) async {
        await shoot(
          tester,
          'page_${entry.key}_${mode.name}',
          const Size(390, 844),
          mode: mode,
          technician: true,
          page: Builder(builder: entry.value),
        );
      }, skip: skip);
    }
  }
}

const _cjkFont = 'Microsoft YaHei';

/// 两个本机保存的账号，看来往账号那一行的排版（凭据是占位串）。
void _mockSavedAccounts() {
  SharedPreferences.setMockInitialValues({
    'saved_accounts': [
      '{"phone":"13800001234","token":"preview","refreshToken":"","tokenKind":"legacy",'
          '"nickname":"林晚","avatarUrl":"","role":"technician","savedAt":1762800000000}',
      '{"phone":"13900005678","token":"preview","refreshToken":"","tokenKind":"legacy",'
          '"nickname":"陈屿","avatarUrl":"","role":"user","savedAt":1762700000000}',
    ],
  });
}

/// 字体样张：三种字样各一行混排，核对中文回退和图标字体有没有接上。
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '// REPAIR & TICKETS 报修与工单 2026 冬季集中维修',
                style: FyType.disp(15, weight: 600, color: c.ink),
              ),
              const SizedBox(height: 12),
              Text(
                '进行中报修 · ACTIVE 现在没有进行中的报修。',
                style: FyType.text(14, color: c.ink2),
              ),
              const SizedBox(height: 12),
              Text(
                'NO.003412 2026.10.12 0 张维修单 待接单',
                style: FyType.mono(13, color: c.ink),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 6,
                children: [
                  FyTag('技术员'),
                  FyTag('加急', tone: FyTone.accent),
                  FyTag('待处理', tone: FyTone.info),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Icon(Icons.qr_code_scanner),
                  SizedBox(width: 12),
                  Icon(Icons.dark_mode_outlined),
                  SizedBox(width: 12),
                  Icon(Icons.refresh),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<TicketModel> _tickets() => [
  TicketModel(
    id: '3412',
    createTime: '2026-12-10 23:11:06',
    deviceType: '笔记本',
    computerBrand: '联想',
    faultType: '无法开机',
    repairDescription: '',
    repairImageUrl: '',
    repairStatus: 'Pending',
    campus: '江安',
    isUrgent: true,
    model: '小新 Pro 16',
  ),
  TicketModel(
    id: '3408',
    createTime: '2026-12-10 19:02:41',
    deviceType: '台式机',
    computerBrand: '戴尔',
    faultType: '蓝屏',
    repairDescription: '',
    repairImageUrl: '',
    repairStatus: 'Repairing',
    campus: '望江',
  ),
  TicketModel(
    id: '3390',
    createTime: '2026-12-09 14:26:10',
    deviceType: '笔记本',
    computerBrand: '华为',
    faultType: '系统卡顿',
    repairDescription: '',
    repairImageUrl: '',
    repairStatus: 'UserConfirming',
    campus: '华西',
  ),
  TicketModel(
    id: '3351',
    createTime: '2026-12-05 10:08:33',
    deviceType: '一体机',
    computerBrand: '苹果',
    faultType: '无法联网',
    repairDescription: '',
    repairImageUrl: '',
    repairStatus: 'Done',
    campus: '江安',
  ),
];

class _Tickets extends TicketProvider {
  final _data = _tickets();

  @override
  List<TicketModel> get tickets => _data;

  // 基类从自己的私有字段推算这两张表，得一并覆写
  @override
  List<TicketModel> get activeTickets =>
      _data.where((t) => !t.isFinished).toList();

  @override
  List<TicketModel> get historyTickets =>
      _data.where((t) => t.isFinished).toList();

  @override
  Future<void> fetchTickets({
    required String role,
    required String uid,
  }) async {}
}

class _Plaza extends PlazaProvider {
  final _data = _tickets().sublist(0, 2);

  @override
  List<TicketModel> get tickets => _data;

  // 基类从自己的私有字段推算这张表，得一并覆写
  @override
  List<TicketModel> get visibleTickets => PlazaFilters.applyFilters(
    _data,
    campus: campusFilter,
    brands: brandFilters,
    devices: deviceFilters,
    faults: faultFilters,
    keyword: keyword,
  ).toList();

  @override
  Future<void> fetchPlaza() async {}
}

class _Overhaul extends OverhaulProvider {
  _Overhaul({required this.signedInAsTech});

  final bool signedInAsTech;

  @override
  bool get hasCurrentActivity => true;

  @override
  String? get currentActivityName => '2026 冬季集中维修';

  @override
  bool get isTechnicianLoggedIn => signedInAsTech;
}

class _Update extends UpdateProvider {
  @override
  Future<UpdateCheckResult> checkForUpdate({bool auto = false}) async =>
      UpdateCheckResult.failed;
}

Future<void> _loadFonts() async {
  Future<ByteData> asset(String path) => rootBundle.load(path);
  await (FontLoader('Chakra Petch')
        ..addFont(asset('assets/fonts/chakra-petch-400.ttf'))
        ..addFont(asset('assets/fonts/chakra-petch-600.ttf'))
        ..addFont(asset('assets/fonts/chakra-petch-700.ttf')))
      .load();
  await (FontLoader('IBM Plex Mono')
        ..addFont(asset('assets/fonts/ibm-plex-mono-400.ttf'))
        ..addFont(asset('assets/fonts/ibm-plex-mono-500.ttf'))
        ..addFont(asset('assets/fonts/ibm-plex-mono-600.ttf')))
      .load();

  // 图标字体不随测试打包，从 SDK 缓存里取
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  );
  if (flutterRoot != null && icons.existsSync()) {
    await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
        .load();
  }

  // 中文：借一台系统黑体。除了样式回退表里的名字，测试引擎自己的默认字体名
  // （sans-serif 等）也一并登记，否则内置的测试字体会把数字和部分汉字画成方块
  const candidates = [
    r'C:\Windows\Fonts\msyh.ttc',
    r'C:\Windows\Fonts\simhei.ttf',
    '/System/Library/Fonts/PingFang.ttc',
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    try {
      final bytes = ByteData.sublistView(file.readAsBytesSync());
      for (final name in const [
        'PingFang SC',
        'Microsoft YaHei',
        'Noto Sans SC',
        'Noto Sans CJK SC',
        'sans-serif',
        'FlutterTest',
        'Ahem',
        'Segoe UI',
      ]) {
        await (FontLoader(name)..addFont(Future.value(bytes))).load();
      }
      return;
    } catch (_) {
      // 这种格式引擎加载不了，试下一个
    }
  }
}
