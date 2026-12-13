import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_dynamic_icon_plus/flutter_dynamic_icon_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../mascot/mascot.dart';
import '../../providers/auth_provider.dart';
import '../../providers/config_provider.dart';
import 'developer_options_page.dart';

/// 软件设置：首页显示偏好（技术员）、桌面图标与开发者选项。
///
/// 偏好持久化在本地，仅影响本设备。主题与文字大小在「我的」页直接调；
/// 关于页、大修登录状态与「记住登录状态」已移除（后者退出登录始终保留
/// 已保存账号）。宽屏（≥720）时分区卡排成两列，窄屏单列。
class AppSettingsPage extends StatefulWidget {
  const AppSettingsPage({super.key});

  @override
  State<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<AppSettingsPage> {
  String _version = '';
  bool _iconSwitching = false;
  String _currentIcon = 'character'; // character: 飞扬娘（默认主图标）/ red: 飞扬娘头像

  bool get _canSwitchIcon => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  // flutter_dynamic_icon_plus 在非黑名单品牌上走 Service 延迟应用（需用户划掉
  // 最近任务才生效）。传入全量主流品牌强制走同步切换分支，切换立即生效。
  static const List<String> _immediateBrands = [
    'huawei',
    'honor',
    'xiaomi',
    'redmi',
    'samsung',
    'oppo',
    'vivo',
    'oneplus',
    'realme',
    'meizu',
    'lenovo',
    'motorola',
    'google',
    'asus',
    'nubia',
    'zte',
    'sony',
    'htc',
    'lg',
    'nothing',
    'nokia',
    'hmd',
    'tecno',
    'infinix',
    'itel',
    'sharp',
    'fujitsu',
  ];

  // 四个图标选项的元数据（每行两个，顺序即展示顺序）。
  // 说明：LogoLight/LogoArt 两个变体已下架，但其系统别名与回显分支保留
  // （兼容曾切换到这两个图标的设备），此处不再提供入口。
  static const List<({String value, String asset, String label})> _iconOptions =
      [
        (value: 'red', asset: 'assets/preview/red_avatar.png', label: '飞扬娘头像'),
        (
          value: 'character',
          asset: 'assets/preview/character_icon.png',
          label: '飞扬娘',
        ),
        (value: 'logo', asset: 'assets/preview/logo_alt.png', label: '黑底标志'),
        (value: 'fyLogo', asset: 'assets/preview/fy_logo.png', label: '白底标志'),
      ];

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadCurrentIcon();
  }

  // 用 try/catch 而非 catchError：catchError 回调返回 null 会让
  // Future<PackageInfo> 以 null 完成，触发非空类型断言错误
  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // 读取失败保持空串，界面展示兜底文案
    }
  }

  Future<void> _loadCurrentIcon() async {
    if (!_canSwitchIcon) return;
    try {
      final name = await FlutterDynamicIconPlus.alternateIconName;
      if (!mounted) return;
      // Android 返回 alias 完整类名（含包名前缀），iOS 返回备用图标名，
      // null = 默认主图标（飞扬娘）。注意派生名需先于其前缀判断。
      setState(() {
        if (name == null) {
          _currentIcon = 'character';
        } else if (name.contains('LogoLight') ||
            name.contains('foc_logo_light')) {
          _currentIcon = 'logoLight';
        } else if (name.contains('LogoArt') || name.contains('foc_logoart')) {
          _currentIcon = 'logoArt';
        } else if (name.contains('MainActivityLogo') ||
            name.contains('foc_logo')) {
          _currentIcon = 'logo';
        } else if (name.contains('FyLogo') || name.contains('foc_fylogo')) {
          _currentIcon = 'fyLogo';
        } else if (name.contains('MainActivityCharacter') ||
            name.contains('foc_character')) {
          _currentIcon = 'character';
        } else {
          // MainActivityRed / foc_red（飞扬娘头像）及未知值兜底
          _currentIcon = 'red';
        }
      });
    } catch (_) {
      // 读取失败保持默认显示
    }
  }

  // 切换应用图标。Android 传 activity-alias 完整类名（包的 String 构造不展开
  // 点前缀）；iOS 传备用图标名，null = 恢复默认主图标。
  Future<void> _switchIcon(String target) async {
    if (_iconSwitching || target == _currentIcon) return;
    if (!_canSwitchIcon) {
      showFyToast(context, '当前平台（桌面端）暂不支持应用内切换图标', tone: FyTone.danger);
      return;
    }
    setState(() => _iconSwitching = true);
    try {
      if (Platform.isAndroid) {
        final pkg = (await PackageInfo.fromPlatform()).packageName;
        final alias = switch (target) {
          'logo' => 'MainActivityLogo',
          'fyLogo' => 'MainActivityFyLogo',
          'red' => 'MainActivityRed',
          _ => 'MainActivityCharacter',
        };
        await FlutterDynamicIconPlus.setAlternateIconName(
          iconName: '$pkg.$alias',
          blacklistBrands: _immediateBrands,
          blacklistManufactures: _immediateBrands,
        );
      } else if (Platform.isIOS) {
        final iconName = switch (target) {
          'logo' => 'foc_logo',
          'logoLight' => 'foc_logo_light',
          'logoArt' => 'foc_logoart',
          'fyLogo' => 'foc_fylogo',
          'character' => null, // null = 恢复默认主图标（飞扬娘）
          'red' => 'foc_red',
          _ => 'foc_character',
        };
        await FlutterDynamicIconPlus.setAlternateIconName(iconName: iconName);
      }
      if (mounted) {
        setState(() => _currentIcon = target);
        showFyToast(context, '图标已更换，桌面可能需要几秒刷新', tone: FyTone.ok);
      }
    } catch (_) {
      if (mounted) {
        showFyToast(context, '图标更换失败，请重试', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _iconSwitching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final auth = context.watch<AuthProvider>();
    final config = context.watch<ConfigProvider>();

    return FyPage(
      en: 'APP SETTINGS',
      title: '软件设置',
      body: FyBody(
        maxWidth: 860,
        children: [
          ..._layoutCards(context, [
            if (auth.isTechnician)
              _card(context, 'HOME DISPLAY', '首页显示', [
                _switchRow(
                  context,
                  '首页显示公告',
                  config.showAnnouncement ? '首页顶部展示最新公告与服务须知' : '首页顶部不展示公告栏',
                  config.showAnnouncement,
                  (v) => config.setShowAnnouncement(v),
                ),
                const SizedBox(height: 4),
                _switchRow(
                  context,
                  '首页显示技术员排行榜',
                  config.showTechRank ? '展示技术员排行榜' : '仅展示进行中工单',
                  config.showTechRank,
                  (v) => config.setShowTechRank(v),
                ),
              ]),
            _card(context, 'APP ICON', '桌面图标', _iconChildren(context)),
            _buildMascotCard(context, config),
            _card(context, 'SYSTEM', '通用', [
              const SizedBox(height: 4),
              FyActionRow(
                '开发者选项',
                meta: '诊断信息与实验功能',
                first: true,
                onTap: () => pushFyPage(context, const DeveloperOptionsPage()),
              ),
              FyKV(
                '版本',
                null,
                last: true,
                child: FyMono(
                  _version.isEmpty ? '—' : 'v$_version',
                  size: 13,
                  color: c.ink,
                ),
              ),
            ]),
          ]),
          const SizedBox(height: 22),
          const Center(child: FyMono('// 以上设置仅保存在本设备')),
        ],
      ),
    );
  }

  // ─────────────── 分区内容 ───────────────

  List<Widget> _iconChildren(BuildContext context) {
    final c = FyColors.of(context);
    return [
      Text(
        _canSwitchIcon ? '选择桌面图标样式，切换后桌面可能需要几秒刷新' : '当前平台暂不支持应用内切换图标',
        style: FyType.text(12, color: c.dim, height: 1.4),
      ),
      const SizedBox(height: 14),
      // 桌面/Web 端不支持切换：整块灰掉并禁用点击，不再让卡片看起来可选。
      Opacity(
        opacity: _canSwitchIcon ? 1 : 0.42,
        child: IgnorePointer(
          ignoring: !_canSwitchIcon,
          child: Column(
            children: [
              for (var i = 0; i < _iconOptions.length; i += 2)
                Row(
                  children: [
                    for (final option in _iconOptions.sublist(
                      i,
                      i + 2 > _iconOptions.length ? _iconOptions.length : i + 2,
                    ))
                      Expanded(child: _iconOption(context, option)),
                    if (_iconOptions.length - i == 1)
                      const Expanded(child: SizedBox.shrink()),
                  ],
                ),
            ],
          ),
        ),
      ),
      if (_iconSwitching) ...[const SizedBox(height: 14), const FyProgress()],
    ];
  }

  // 应用图标选项：预览图 + 名称，选中加强调色边框和方块勾
  Widget _iconOption(
    BuildContext context,
    ({String value, String asset, String label}) option,
  ) {
    final c = FyColors.of(context);
    final selected = _currentIcon == option.value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _iconSwitching ? null : () => _switchIcon(option.value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? c.panel2 : Colors.transparent,
          border: Border.all(
            color: selected ? c.accent : c.rule,
            width: selected ? 2 : Fy.hairline,
          ),
        ),
        child: Column(
          children: [
            Image.asset(
              option.asset,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                  Icons.broken_image_outlined,
                  size: 20,
                  color: c.dim,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              option.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(
                12,
                weight: 600,
                color: selected ? c.ink : c.ink2,
              ),
            ),
            const SizedBox(height: 6),
            // 选中记号：强调色方块勾；未选中是细线空方块
            Container(
              width: 16,
              height: 16,
              decoration: selected
                  ? null
                  : BoxDecoration(border: Border.all(color: c.gray)),
              color: selected ? c.accent : null,
              child: selected
                  ? Icon(Icons.check, size: 14, color: c.onAccent)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────── 通用部件 ───────────────

  /// 开关行：标题 + 说明在左，开关在右。
  /// 飞扬娘：总开关 + 说话风格 + 分页面/业务两组的单独开关。
  Widget _buildMascotCard(BuildContext context, ConfigProvider config) {
    final c = FyColors.of(context);
    const pageSlots = <MascotSlot>[
      MascotSlot.login,
      MascotSlot.home,
      MascotSlot.services,
      MascotSlot.me,
      MascotSlot.wiki,
    ];
    const workSlots = <MascotSlot>[
      MascotSlot.tickets,
      MascotSlot.overhaul,
      MascotSlot.toolbox,
      MascotSlot.techCard,
    ];
    Widget slotRow(MascotSlot slot) => _switchRow(
      context,
      slot.label,
      null,
      config.mascotSlotEnabled(slot),
      (v) => config.setMascotSlot(slot, v),
    );

    return _card(context, 'MASCOT', '飞扬娘', [
      _switchRow(
        context,
        '显示飞扬娘',
        null,
        config.showMascot,
        (v) => config.setShowMascot(v),
      ),
      if (config.showMascot) ...[
        const SizedBox(height: 12),
        Text('说话风格', style: FyType.text(13, weight: 600, color: c.ink)),
        const SizedBox(height: 6),
        FySegmented(
          options: MascotTone.values.map((t) => t.label).toList(),
          current: config.mascotTone.index,
          onChanged: (i) => config.setMascotTone(MascotTone.values[i]),
        ),
        const SizedBox(height: 14),
        FyMono('// 页面', size: 11, color: c.dim),
        for (final slot in pageSlots) slotRow(slot),
        const SizedBox(height: 8),
        FyMono('// 业务', size: 11, color: c.dim),
        for (final slot in workSlots) slotRow(slot),
      ],
    ]);
  }

  Widget _switchRow(
    BuildContext context,
    String title,
    String? subtitle,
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
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: FyType.text(12, color: c.dim, height: 1.4),
                  ),
                ],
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
