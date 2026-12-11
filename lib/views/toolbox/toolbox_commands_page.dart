import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../fy/fy.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/toolbox_service.dart';

/// 排障维护命令：静态清单，本地搜索；点命令块即复制，管理员命令在提示里注明。
class ToolboxCommandsPage extends StatefulWidget {
  const ToolboxCommandsPage({super.key});

  @override
  State<ToolboxCommandsPage> createState() => _ToolboxCommandsPageState();
}

class _ToolboxCommandsPageState extends State<ToolboxCommandsPage> {
  String _keyword = '';

  @override
  Widget build(BuildContext context) {
    final commands = ToolboxService().getAllCommands().where(_matches).toList();
    return FyPage(
      en: 'COMMANDS',
      title: '排障维护命令',
      body: FyBody(
        maxWidth: 860,
        children: [
          FySearchField(
            hint: '搜索排障命令（如 sfc, winsock, 蓝屏）...',
            onChanged: (v) => setState(() => _keyword = v),
          ),
          const SizedBox(height: 16),
          if (commands.isEmpty)
            const FyEmpty('未找到相关排障命令', subtitle: '尝试搜索常见词：sfc、dns、ip 或 修复。')
          else
            for (final cmd in commands) ...[
              _CommandCard(cmd: cmd),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  bool _matches(TroubleshootCommand cmd) {
    if (_keyword.isEmpty) return true;
    final k = _keyword.toLowerCase();
    return cmd.title.toLowerCase().contains(k) ||
        cmd.description.toLowerCase().contains(k) ||
        cmd.command.toLowerCase().contains(k);
  }
}

class _CommandCard extends StatelessWidget {
  const _CommandCard({required this.cmd});

  final TroubleshootCommand cmd;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final risky = cmd.riskLevel != CommandRiskLevel.safe;
    return FyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行用 Row + Expanded（Expanded 不能放进 Wrap，会抛渲染异常）
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FyTag(cmd.riskLevel.label, tone: risky ? FyTone.warn : FyTone.ok),
              if (cmd.requireAdmin) ...[
                const SizedBox(width: 6),
                const FyTag('管理员', tone: FyTone.accent),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  cmd.title,
                  style: FyType.disp(
                    14,
                    weight: 700,
                    color: c.ink,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            cmd.description,
            style: FyType.text(13, color: c.ink2, height: 1.5),
          ),
          const SizedBox(height: 12),
          // 整块命令可点复制：技术员线下指导时最常用的动作
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => _copy(context),
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c.panel2,
                  border: Border.all(color: c.rule),
                ),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '> ${cmd.command}',
                        style: FyType.mono(13, color: c.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.copy_outlined, size: 16, color: c.dim),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.help_outline, size: 14, color: c.dim),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  cmd.riskLevel.description,
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: cmd.command));
    HapticFeedback.selectionClick();
    showFyToast(
      context,
      cmd.requireAdmin ? '已复制命令！请在【管理员终端】中粘贴运行' : '已复制命令到剪贴板',
      tone: FyTone.ok,
    );
  }
}
