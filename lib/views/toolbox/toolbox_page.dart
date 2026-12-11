import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../fy/fy.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/toolbox_service.dart';
import 'gpu_drivers_page.dart';
import 'network_diag_page.dart';
import 'os_images_page.dart';
import 'toolbox_category_page.dart';
import 'toolbox_commands_page.dart';

/// 磁贴：图标 + 名称；[itemId] 对应 ToolboxService 清单，[page] 是整页入口。
class _Entry {
  const _Entry(this.icon, this.label, {this.itemId, this.pageBuilder});

  final IconData icon;
  final String label;
  final String? itemId;
  final WidgetBuilder? pageBuilder;
}

class _Section {
  const _Section(this.en, this.cn, this.items);

  final String en;
  final String cn;
  final List<_Entry> items;
}

final List<_Section> _sections = [
  _Section('INSTALL', '装机与引导', [
    _Entry(
      Icons.album_outlined,
      '原版镜像',
      pageBuilder: (_) => const OsImagesPage(),
    ),
    const _Entry(Icons.usb_outlined, '微PE工具', itemId: 'wepe'),
    const _Entry(Icons.save_outlined, 'Ventoy', itemId: 'ventoy'),
    const _Entry(Icons.build_outlined, 'Rufus', itemId: 'rufus'),
  ]),
  _Section('RUNTIMES', '必备运行库', [
    const _Entry(Icons.memory_outlined, 'VC++合集', itemId: 'msvc_runtime'),
    const _Entry(
      Icons.restart_alt_outlined,
      'DirectX修复',
      itemId: 'directx_official',
    ),
    const _Entry(Icons.grid_view_outlined, '.NET运行时', itemId: 'dotnet_runtime'),
    _Entry(
      Icons.apps_outlined,
      '全部运行库',
      pageBuilder: (_) =>
          const ToolboxCategoryPage(category: ToolCategory.runtimes),
    ),
  ]),
  _Section('SOFTWARE', '实用软件', [
    const _Entry(Icons.handyman_outlined, '图吧工具箱', itemId: 'tbtool'),
    const _Entry(Icons.folder_zip_outlined, '7-Zip解压', itemId: '7zip'),
    const _Entry(
      Icons.cleaning_services_outlined,
      'Geek卸载',
      itemId: 'geek_uninstaller',
    ),
    const _Entry(Icons.search_outlined, 'Everything', itemId: 'everything'),
    _Entry(
      Icons.speed_outlined,
      '显卡驱动',
      pageBuilder: (_) => const GpuDriversPage(),
    ),
    _Entry(
      Icons.expand_outlined,
      '更多软件',
      pageBuilder: (_) =>
          const ToolboxCategoryPage(category: ToolCategory.software),
    ),
  ]),
  _Section('DIAGNOSE', '诊断与排障', [
    // 浏览器沙盒探测不了原始 TCP 连接，Web 端不展示本机网络检查
    if (!kIsWeb)
      _Entry(
        Icons.network_check_outlined,
        '本机网络检查',
        pageBuilder: (_) => const NetworkDiagPage(),
      ),
    _Entry(
      Icons.terminal_outlined,
      '排障命令',
      pageBuilder: (_) => const ToolboxCommandsPage(),
    ),
  ]),
];

/// 工具箱：装机引导、运行库、实用软件与排障工具的入口集合。
/// 数据来自本地静态清单（ToolboxService），无网络依赖。
class ToolboxPage extends StatelessWidget {
  const ToolboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = ToolboxService().getAllItems();
    return FyPage(
      en: 'TOOLBOX',
      title: '工具箱',
      body: FyBody(
        maxWidth: 860,
        children: [
          for (final section in _sections) ...[
            _SectionHeader(en: section.en, cn: section.cn),
            _TileGrid(
              children: [
                for (final entry in section.items)
                  Builder(
                    builder: (context) {
                      final item = entry.itemId == null
                          ? null
                          : items
                                .where((i) => i.id == entry.itemId)
                                .firstOrNull;
                      return _Tile(
                        icon: entry.icon,
                        label: entry.label,
                        onTap: () => _open(context, entry, item),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 22),
          ],
        ],
      ),
    );
  }

  void _open(BuildContext context, _Entry entry, ToolboxItem? item) {
    final pageBuilder = entry.pageBuilder;
    if (pageBuilder != null) {
      pushFyPage(context, pageBuilder(context));
      return;
    }
    // 清单里缺 id 时跳过而不是静默展示别的工具
    if (item == null) return;
    _showItemSheet(context, item);
  }

  /// 工具详情：说明与官网/下载链接。
  void _showItemSheet(BuildContext context, ToolboxItem item) {
    final hasDownload =
        item.downloadUrl != null && item.downloadUrl != item.officialUrl;
    showFySheet<void>(
      context,
      en: 'TOOL',
      title: item.name,
      children: [
        Builder(
          builder: (sheetContext) {
            final c = FyColors.of(sheetContext);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    if (item.isFoss) const FyTag('开源'),
                    for (final tag in item.tags) FyTag('#$tag'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.desc,
                  style: FyType.text(14, color: c.ink, height: 1.5),
                ),
                if (item.detail != null && item.detail!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  FyPanel(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      item.detail!,
                      style: FyType.text(13, color: c.ink2, height: 1.5),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FyButton(
                        '复制官网',
                        kind: FyButtonKind.ghost,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: item.officialUrl),
                          );
                          HapticFeedback.selectionClick();
                          Navigator.pop(sheetContext);
                          showFyToast(sheetContext, '已复制官网链接', tone: FyTone.ok);
                        },
                      ),
                    ),
                    if (hasDownload) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: FyButton(
                          '下载页',
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _launch(sheetContext, item.downloadUrl!);
                          },
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyButton(
                        '访问官网',
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _launch(sheetContext, item.officialUrl);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// 系统浏览器打开；解析失败给一条明确的错误提示。
  Future<void> _launch(BuildContext context, String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null) {
      if (context.mounted) {
        showFyToast(context, '无效的链接', tone: FyTone.danger);
      }
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showFyToast(context, '无法打开系统浏览器，请复制链接手动打开', tone: FyTone.warn);
      await Clipboard.setData(ClipboardData(text: raw));
    }
  }
}

/// 分区标题：黄色短杠 + 英文眉标 + 中文名。
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.en, required this.cn});

  final String en;
  final String cn;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(width: 14, height: 3, color: c.mark),
          const SizedBox(width: 8),
          FyEyebrow(en),
          const SizedBox(width: 10),
          Text(cn, style: FyType.disp(15, weight: 700, color: c.ink)),
        ],
      ),
    );
  }
}

/// 磁贴网格：宽屏 4 列，窄屏 2 列。
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.sizeOf(context).width >= 560 ? 4 : 2;
    final rows = (children.length + columns - 1) ~/ columns;
    return Column(
      children: [
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var col = 0; col < columns; col++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: col == columns - 1 ? 0 : 10,
                      bottom: 10,
                    ),
                    child: r * columns + col < children.length
                        ? children[r * columns + col]
                        : null,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// 工具磁贴：图标方块 + 名称。
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onHighlightChanged: (_) => HapticFeedback.selectionClick(),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: Container(
            height: 86,
            decoration: BoxDecoration(
              color: c.panel,
              border: Border.all(color: c.rule),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 26, color: c.ink2),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(13, weight: 600, color: c.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
