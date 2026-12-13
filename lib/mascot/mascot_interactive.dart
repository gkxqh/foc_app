import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fy/fy.dart';
import '../providers/config_provider.dart';
import 'mascot_assets.dart';
import 'mascot_config.dart';
import 'mascot_lines.dart';
import 'mascot_widget.dart';

/// 可点击互动的飞扬娘：点击随机冒一句台词，4 秒后自动收起。
/// 风格为「只放图不说话」时不弹气泡，也不响应点击。
/// 显示与否由 [slot] 对应的分类开关 + 总开关共同决定。
class MascotInteractive extends StatefulWidget {
  const MascotInteractive(
    this.pose, {
    super.key,
    required this.slot,
    this.height = 110,
    this.semanticLabel,
    this.forceDark = false,
    this.bubbleBelow = false,
    this.bubbleHeight = 46,
  });

  final MascotPose pose;
  final MascotSlot slot;
  final double height;
  final String? semanticLabel;
  final bool forceDark;

  /// 顶栏等上方空间有限的场景，让气泡向下展开而不是顶出屏幕。
  final bool bubbleBelow;

  /// 气泡区固定高度：没有台词时也占位，点击不会把吉祥物顶得跳一下。
  final double bubbleHeight;

  @override
  State<MascotInteractive> createState() => _MascotInteractiveState();
}

class _MascotInteractiveState extends State<MascotInteractive> {
  String? _line;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onTap() {
    final config = context.read<ConfigProvider>();
    if (!config.mascotVisible(widget.slot)) return;
    final line = MascotLines.randomTap(config.mascotTone, slot: widget.slot);
    if (line == null) return;
    _timer?.cancel();
    setState(() => _line = line);
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _line = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    // 分类开关或总开关关闭时整体不占位，避免已弹出的气泡残留。
    // 同时读取人设：冷面/元气用各自专属图片，混合/静默沿用页面原始姿态。
    var tone = MascotTone.mixed;
    try {
      final config = context.watch<ConfigProvider>();
      if (!config.mascotVisible(widget.slot)) {
        return const SizedBox.shrink();
      }
      tone = config.mascotTone;
    } on ProviderNotFoundException {
      // 单测无 Provider 时按默认开启处理
    }
    final c = FyColors.of(context);
    final pose = switch (tone) {
      MascotTone.cold => MascotPose.cool,
      MascotTone.lively => MascotPose.lively,
      _ => widget.pose,
    };
    final mascot = MascotWidget.pose(
      pose,
      slot: widget.slot,
      height: widget.height,
      forceDark: widget.forceDark,
      semanticLabel: widget.semanticLabel ?? '飞扬娘，点击互动',
      onTap: _onTap,
    );
    // 预留区放进 Column 决定整体尺寸；气泡用 Positioned 浮在预留区内，
    // 不参与布局，所以弹出时不会再挤压/推移吉祥物。
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.bubbleBelow) SizedBox(height: widget.bubbleHeight),
            mascot,
            if (widget.bubbleBelow) SizedBox(height: widget.bubbleHeight),
          ],
        ),
        if (_line != null)
          Positioned(
            top: widget.bubbleBelow ? widget.height + 4 : null,
            bottom: widget.bubbleBelow ? null : widget.height + 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: c.panel2,
                  border: Border.all(color: c.rule),
                  borderRadius: BorderRadius.circular(Fy.cut),
                ),
                child: Text(
                  _line!,
                  textAlign: TextAlign.center,
                  style: FyType.text(12.5, color: c.ink, height: 1.3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
