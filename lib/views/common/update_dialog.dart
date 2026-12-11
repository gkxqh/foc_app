import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/app_update_model.dart';
import '../../providers/update_provider.dart';
import '../tickets/announcement_page.dart' show fyMarkdownStyle;

/// 更新弹窗：随 UpdateProvider 状态切换 新版本信息 / 下载进度 / 失败重试。
/// [fromAutoCheck] 为 true（启动静默检查）时提供「忽略此版本」免打扰出口；
/// 手动检查场景用户意图明确，不展示忽略项。
Future<void> showUpdateDialog(
  BuildContext context, {
  required bool fromAutoCheck,
}) {
  final update = context.read<UpdateProvider>();
  update.setDialogVisible(true);
  // 下载进行中不允许点外部误关，弹窗内始终有明确的取消/关闭按钮
  return showFyDialog<void>(
    context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialogBody(fromAutoCheck: fromAutoCheck),
  ).whenComplete(() => update.setDialogVisible(false));
}

class _UpdateDialogBody extends StatelessWidget {
  final bool fromAutoCheck;

  const _UpdateDialogBody({required this.fromAutoCheck});

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Consumer<UpdateProvider>(
      builder: (context, update, _) {
        final info = update.info;
        return FyDialog(
          en: 'UPDATE',
          title: switch (update.status) {
            UpdateStatus.downloading => '正在下载更新',
            UpdateStatus.installing => '准备安装',
            UpdateStatus.error => '更新失败',
            _ => '发现新版本',
          },
          body: info == null
              ? const SizedBox.shrink()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '最新版本 v${info.version}，当前 v${update.currentVersion}',
                      style: FyType.text(13, color: c.dim),
                    ),
                    const SizedBox(height: 12),
                    ..._buildContent(context, update, info),
                  ],
                ),
          actions: _buildActions(context, update),
        );
      },
    );
  }

  List<Widget> _buildContent(
    BuildContext context,
    UpdateProvider update,
    AppUpdateInfo info,
  ) {
    final c = FyColors.of(context);
    switch (update.status) {
      case UpdateStatus.downloading:
        final percent = (update.progress * 100).toStringAsFixed(0);
        return [
          // 不知道总大小时进度条来回走，知道后按格跳
          FyProgress(
            value: info.downloadSize > 0 ? update.progress.clamp(0.0, 1.0) : null,
          ),
          const SizedBox(height: 10),
          FyMono(
            info.downloadSize > 0
                ? '$percent% · 共 ${(info.downloadSize / 1024 / 1024).toStringAsFixed(1)} MB'
                : '$percent%',
          ),
        ];
      case UpdateStatus.installing:
        return [
          Row(
            children: [
              const SizedBox(width: 72, child: FyProgress()),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '正在调起安装程序…',
                  style: FyType.text(14, color: c.ink2),
                ),
              ),
            ],
          ),
        ];
      case UpdateStatus.error:
        return [
          FyNotice(
            update.errorMessage ?? '出了点问题，请稍后重试',
            tone: FyTone.danger,
          ),
        ];
      default:
        final changelog = info.changelog.trim();
        if (changelog.isEmpty) return const [SizedBox.shrink()];
        // noScroll: 渲染为 Column，支持固有尺寸查询（滚动由对话框的正文区提供），
        // 与首页公告的修复方式一致
        return [
          Markdown(
            data: changelog,
            selectable: false,
            noScroll: true,
            styleSheet: fyMarkdownStyle(context),
          ),
        ];
    }
  }

  List<Widget> _buildActions(BuildContext context, UpdateProvider update) {
    switch (update.status) {
      case UpdateStatus.downloading:
        return [
          FyButton(
            '取消下载',
            kind: FyButtonKind.ghost,
            onPressed: update.cancelDownload,
          ),
        ];
      case UpdateStatus.installing:
        return [
          FyButton(
            '后台',
            kind: FyButtonKind.ghost,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ];
      case UpdateStatus.error:
        return [
          FyButton(
            '关闭',
            kind: FyButtonKind.ghost,
            onPressed: () => Navigator.of(context).pop(),
          ),
          FyButton('重试', onPressed: update.updateNow),
        ];
      default:
        return [
          if (fromAutoCheck)
            FyButton(
              '忽略此版本',
              kind: FyButtonKind.ghost,
              onPressed: () async {
                await update.markIgnored();
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          FyButton(
            '以后再说',
            kind: FyButtonKind.ghost,
            onPressed: () => Navigator.of(context).pop(),
          ),
          FyButton('立即更新', onPressed: update.updateNow),
        ];
    }
  }
}
