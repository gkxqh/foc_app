import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, kProfileMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/layout/window_class.dart';
import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dev_options_provider.dart';
import '../../providers/overhaul_provider.dart';
import '../../services/widget_snapshot_service.dart';

/// 开发者选项：实验功能开关 + 只读诊断信息。
/// 全部内容发布版可带：不含任何鉴权绕过，诊断信息不展示 token / 手机号 / 接单凭据。
class DeveloperOptionsPage extends StatefulWidget {
  const DeveloperOptionsPage({super.key});

  @override
  State<DeveloperOptionsPage> createState() => _DeveloperOptionsPageState();
}

class _DeveloperOptionsPageState extends State<DeveloperOptionsPage> {
  PackageInfo? _packageInfo;
  String _widgetSummary = '—';

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
    _loadWidgetSummary();
  }

  // 用 try/catch 而非 catchError（见 about_page 同名注释）
  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _packageInfo = info);
    } catch (_) {
      // 读取失败保持 null，界面显示兜底
    }
  }

  /// 桌面小组件快照摘要（仅 Android 有小组件；其他平台与读取失败显示 "—"）
  Future<void> _loadWidgetSummary() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final raw = await HomeWidget.getWidgetData<String>(
        WidgetSnapshotService.payloadKey,
      );
      if (!mounted) return;
      if (raw == null || raw.isEmpty) {
        setState(() => _widgetSummary = '无快照');
        return;
      }
      final map = jsonDecode(raw);
      if (map is! Map) {
        setState(() => _widgetSummary = '快照格式异常');
        return;
      }
      final ts = map['ts'];
      final written = ts is int
          ? DateTime.fromMillisecondsSinceEpoch(ts).toString().split('.').first
          : '未知时间';
      final count = map['countTotal'] ?? (map['tickets'] as List?)?.length ?? 0;
      setState(
        () => _widgetSummary =
            'schema v${map['v'] ?? '?'} · $written · 工单 $count 条',
      );
    } catch (_) {
      if (mounted) setState(() => _widgetSummary = '读取失败');
    }
  }

  String get _buildMode =>
      kDebugMode ? 'debug' : (kProfileMode ? 'profile' : 'release');

  String get _platformText {
    if (kIsWeb) return 'Web';
    return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
  }

  String _layoutText(BuildContext context) {
    if (useTwoPane(context)) return '侧边导航 + 列表-详情双栏';
    if (useSideNavigation(context)) return '侧边导航 + 单栏';
    return '底部导航 + 单栏';
  }

  /// 诊断行：label → value（有序；复制时按同一顺序逐行输出）
  List<(String, String)> _diagnostics(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final info = _packageInfo;
    return [
      ('版本', info == null ? '读取中…' : '${info.version} (${info.buildNumber})'),
      ('构建模式', _buildMode),
      ('平台', _platformText),
      (
        '屏幕',
        '${size.width.toStringAsFixed(0)} × ${size.height.toStringAsFixed(0)} dp'
            ' @${dpr.toStringAsFixed(1)}x · 文字 ${textScale.toStringAsFixed(2)}x',
      ),
      ('布局', _layoutText(context)),
      (
        '登录',
        !auth.isLoggedIn || user == null
            ? '未登录'
            : 'uid ${user.uid} · ${user.role} · ${user.campus.isEmpty ? '校区未设' : user.campus}',
      ),
      ('API 地址', ApiConstants.rootApiUrl),
      ('小组件快照', _widgetSummary),
    ];
  }

  void _copyDiagnostics(BuildContext context) {
    final lines = _diagnostics(context).map((e) => '${e.$1}: ${e.$2}');
    Clipboard.setData(ClipboardData(text: lines.join('\n')));
    HapticFeedback.selectionClick();
    showFyToast(context, '诊断信息已复制', tone: FyTone.ok);
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final dev = context.watch<DevOptionsProvider>();

    return FyPage(
      en: 'DEV OPTIONS',
      title: '开发者选项',
      body: FyBody(
        maxWidth: 860,
        children: [
          _card('EXPERIMENT', '实验功能', [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '显示「无需确认直接结束工单」',
                        style: FyType.text(14, weight: 600, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '技术员工单详情在维修中/等待用户确认状态下出现直接结束入口',
                        style: FyType.text(12, color: c.dim, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FySwitch(
                  value: dev.directFinishEnabled,
                  onChanged: (v) => context
                      .read<DevOptionsProvider>()
                      .setDirectFinishEnabled(v),
                ),
              ],
            ),
          ]),
          const SizedBox(height: 18),
          _card('LAYOUT', '布局调试', [
            Text('布局模式', style: FyType.text(14, weight: 600, color: c.ink)),
            const SizedBox(height: 10),
            FySegmented(
              options: const ['自动', '手机', '侧栏', '双栏'],
              current: switch (dev.layoutMode) {
                LayoutMode.auto => 0,
                LayoutMode.compact => 1,
                LayoutMode.medium => 2,
                LayoutMode.expanded => 3,
              },
              onChanged: (i) =>
                  context.read<DevOptionsProvider>().setLayoutMode(switch (i) {
                    1 => LayoutMode.compact,
                    2 => LayoutMode.medium,
                    3 => LayoutMode.expanded,
                    _ => LayoutMode.auto,
                  }),
            ),
            const SizedBox(height: 10),
            Text(
              '当前实际布局：${_layoutText(context)}',
              style: FyType.text(12, color: c.dim),
            ),
          ]),
          const SizedBox(height: 18),
          _card('OVERHAUL', '大修调试', [
            FyActionRow(
              '重置大修身份选择',
              meta: '下次进入大修时重新询问身份',
              onTap: () async {
                await context.read<OverhaulProvider>().resetDefaultRole();
                if (!context.mounted) return;
                showFyToast(context, '大修身份选择已重置', tone: FyTone.ok);
              },
            ),
          ]),
          const SizedBox(height: 18),
          _card('DIAGNOSTICS', '诊断信息', [
            for (final row in _diagnostics(context)) FyKV(row.$1, row.$2),
            const SizedBox(height: 12),
            Text(
              '不含 token、手机号与接单凭据，可直接粘贴到意见反馈中',
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
            const SizedBox(height: 14),
            FyButton(
              '复制诊断信息',
              kind: FyButtonKind.ghost,
              expand: true,
              icon: Icons.copy_outlined,
              onPressed: () => _copyDiagnostics(context),
            ),
          ]),
          const SizedBox(height: 14),
          FyMono('以上设置仅保存在本设备', size: 11),
        ],
      ),
    );
  }

  /// 分区卡片：黄色短杠 + 英文眉标 + 中文名。
  Widget _card(String en, String cn, List<Widget> children) {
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
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}
