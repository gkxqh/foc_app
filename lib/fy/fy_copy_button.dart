import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fy_button.dart';
import 'fy_colors.dart';
import 'fy_overlays.dart';

/// 复制类按钮：点按把 [value] 写入剪贴板，黄条穿过并短暂显示
/// [doneLabel]（默认「已复制」），同时弹 [toast]（默认「已复制」）。
///
/// 只用于成功后停留在当前页面的复制操作；点击后跳转、关弹窗的
/// 按钮看不到动画，不要用这个（直接 FyButton + toast）。
class FyCopyButton extends StatefulWidget {
  const FyCopyButton(
    this.label, {
    super.key,
    required this.value,
    this.toast,
    this.doneLabel = '已复制',
    this.kind = FyButtonKind.ghost,
    this.expand = false,
    this.icon,
  });

  final String label;
  final String value;

  /// 成功 toast 文案；不传则用「已复制」。
  final String? toast;
  final String doneLabel;
  final FyButtonKind kind;
  final bool expand;
  final IconData? icon;

  @override
  State<FyCopyButton> createState() => _FyCopyButtonState();
}

class _FyCopyButtonState extends State<FyCopyButton> {
  int _doneTick = 0;

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.value));
    HapticFeedback.selectionClick();
    setState(() => _doneTick++);
    showFyToast(context, widget.toast ?? '已复制', tone: FyTone.ok);
  }

  @override
  Widget build(BuildContext context) {
    return FyButton(
      widget.label,
      kind: widget.kind,
      expand: widget.expand,
      icon: widget.icon,
      doneTick: _doneTick,
      doneLabel: widget.doneLabel,
      onPressed: _copy,
    );
  }
}
