import 'package:flutter/material.dart';

import 'fy_button.dart';
import 'fy_colors.dart';
import 'fy_marks.dart';
import 'fy_primitives.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

/// 提示条本体：反色条 + 左侧强调色旗。一般用 [showFyToast] 弹出。
class FyToast extends StatelessWidget {
  const FyToast(this.text, {super.key, this.tone = FyTone.accent});

  final String text;
  final FyTone tone;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        color: c.ink,
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: fyToneColor(c, tone)),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Text(
                    text,
                    style: FyType.text(
                      14,
                      weight: 600,
                      color: c.paper,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

OverlayEntry? _currentToast;

/// 弹一条提示：从左擦入 280ms，停 2 秒，向右擦掉 160ms。
/// [bottomOffset] 是距底部的距离，默认让开底部标签栏。
void showFyToast(
  BuildContext context,
  String text, {
  FyTone tone = FyTone.accent,
  double bottomOffset = 88,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  // 同一时刻只留一条：新提示直接替换旧的
  _currentToast?.remove();
  _currentToast = null;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _ToastHost(
      text: text,
      tone: tone,
      bottomOffset: bottomOffset,
      onDone: () {
        entry.remove();
        if (identical(_currentToast, entry)) _currentToast = null;
      },
    ),
  );
  _currentToast = entry;
  overlay.insert(entry);
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({
    required this.text,
    required this.tone,
    required this.bottomOffset,
    required this.onDone,
  });

  final String text;
  final FyTone tone;
  final double bottomOffset;
  final VoidCallback onDone;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wipe = AnimationController(vsync: this);
  bool _leaving = false;
  bool _wired = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wired) return;
    _wired = true;
    final inDuration = Fy.d(context, Fy.toastIn);
    _wipe.duration = inDuration;
    _wipe.forward();
    Future<void>.delayed(inDuration + Fy.d(context, Fy.toastHold), () async {
      if (!mounted) return;
      setState(() => _leaving = true);
      await _wipe.animateTo(
        0,
        duration: Fy.d(context, Fy.toastOut),
        curve: Fy.mech,
      );
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _wipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Positioned(
      left: Fy.pagePad,
      right: Fy.pagePad,
      bottom: widget.bottomOffset + bottom,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AnimatedBuilder(
            animation: _wipe,
            builder: (context, child) => ClipRect(
              clipper: _ToastClipper(_wipe.value.clamp(0.0, 1.0), _leaving),
              child: child,
            ),
            child: FyToast(widget.text, tone: widget.tone),
          ),
        ),
      ),
    );
  }
}

/// 进入时从左露出到 t；退出时左缘向右收。
class _ToastClipper extends CustomClipper<Rect> {
  const _ToastClipper(this.t, this.leaving);

  final double t;
  final bool leaving;

  @override
  Rect getClip(Size size) {
    final width = size.width * t;
    return leaving
        ? Rect.fromLTWH(size.width - width, 0, width, size.height)
        : Rect.fromLTWH(0, 0, width, size.height);
  }

  @override
  bool shouldReclip(_ToastClipper old) => old.t != t || old.leaving != leaving;
}

/// 底部面板的框架：顶部一条斜线纹带 + 抓手，眉标 + 标题，下面是内容。
/// 左上角大切角。
class FySheet extends StatelessWidget {
  const FySheet({
    super.key,
    required this.en,
    required this.title,
    required this.children,
  });

  final String en;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    const shape = FyCutBorder(topLeft: Fy.cutLarge);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.panel, shape: shape),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: shape),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 18,
                child: FyHatch(
                  child: Center(
                    child: Container(width: 40, height: 4, color: c.ink),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Fy.pagePad,
                  12,
                  Fy.pagePad,
                  8,
                ),
                child: FyPair(en, title),
              ),
              // 内容可滚动：选项多时不出屏，短内容仍按实际高度贴底
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: Fy.pagePad),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
              SizedBox(height: 12 + MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }
}

/// 打开底部面板：从下推入 360ms，推回 240ms，遮罩淡入 200ms，不弹跳。
/// 面板里有输入框时，键盘弹出后面板让到键盘上方。
Future<T?> showFySheet<T>(
  BuildContext context, {
  required String en,
  required String title,
  required List<Widget> children,
}) {
  final still = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: FyColors.of(context).scrim,
      transitionDuration: still ? Duration.zero : Fy.sheetIn,
      reverseTransitionDuration: still ? Duration.zero : Fy.sheetOut,
      pageBuilder: (context, _, _) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: FySheet(en: en, title: title, children: children),
        ),
      ),
      transitionsBuilder: (context, animation, _, child) {
        final t = animation.status == AnimationStatus.reverse
            ? Fy.mech.flipped.transform(animation.value)
            : Fy.mech.transform(animation.value);
        return FractionalTranslation(
          translation: Offset(0, 1 - t),
          child: child,
        );
      },
    ),
  );
}

/// 确认对话框：从上往下通电 280ms，从下往上关上 180ms。
/// 返回是否点了确认。
Future<bool> showFyConfirm(
  BuildContext context, {
  required String title,
  String? en,
  String? body,
  String confirmText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) async {
  final still = MediaQuery.disableAnimationsOf(context);
  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: FyColors.of(context).scrim,
      transitionDuration: still ? Duration.zero : Fy.dialogIn,
      reverseTransitionDuration: still ? Duration.zero : Fy.dialogOut,
      pageBuilder: (context, _, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Fy.pagePad),
          child: Material(
            type: MaterialType.transparency,
            child: _FyConfirm(
              title: title,
              en: en,
              body: body,
              confirmText: confirmText,
              cancelText: cancelText,
              danger: danger,
            ),
          ),
        ),
      ),
      transitionsBuilder: (context, animation, _, child) {
        final t = animation.status == AnimationStatus.reverse
            ? Fy.mech.flipped.transform(animation.value)
            : Fy.mech.transform(animation.value);
        return ClipRect(
          clipper: FyFractionClipper(t, axis: Axis.vertical),
          child: child,
        );
      },
    ),
  );
  return result ?? false;
}

class _FyConfirm extends StatelessWidget {
  const _FyConfirm({
    required this.title,
    required this.en,
    required this.body,
    required this.confirmText,
    required this.cancelText,
    required this.danger,
  });

  final String title;
  final String? en;
  final String? body;
  final String confirmText;
  final String cancelText;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: c.panel,
          border: Border(
            top: BorderSide(color: c.rule),
            right: BorderSide(color: c.rule),
            bottom: BorderSide(color: c.rule),
            left: BorderSide(color: c.accent, width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (en != null) FyEyebrow(en!, slash: true),
            Text(
              title,
              style: FyType.disp(18, weight: 700, color: c.ink, height: 1.3),
            ),
            if (body != null) ...[
              const SizedBox(height: 10),
              Text(body!, style: FyType.text(14, color: c.ink2, height: 1.5)),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FyButton(
                    cancelText,
                    kind: FyButtonKind.ghost,
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FyButton(
                    confirmText,
                    kind: danger ? FyButtonKind.danger : FyButtonKind.primary,
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 打开通用对话框：转场与 [showFyConfirm] 相同（从上往下通电 280ms）。
/// [builder] 一般返回 [FyDialog]；内容随状态变化时在 builder 里接状态管理。
Future<T?> showFyDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final still = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: barrierDismissible,
      barrierLabel: '关闭',
      barrierColor: FyColors.of(context).scrim,
      transitionDuration: still ? Duration.zero : Fy.dialogIn,
      reverseTransitionDuration: still ? Duration.zero : Fy.dialogOut,
      pageBuilder: (context, _, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Fy.pagePad),
          child: Material(
            type: MaterialType.transparency,
            child: Builder(builder: builder),
          ),
        ),
      ),
      transitionsBuilder: (context, animation, _, child) {
        final t = animation.status == AnimationStatus.reverse
            ? Fy.mech.flipped.transform(animation.value)
            : Fy.mech.transform(animation.value);
        return ClipRect(
          clipper: FyFractionClipper(t, axis: Axis.vertical),
          child: child,
        );
      },
    ),
  );
}

/// 通用对话框：与确认框同一套外观（面板底、左侧强调边、眉标 + 标题），
/// 正文与按钮由调用方给。正文最多占六成屏高，更长的内容滚动，
/// 标题与按钮留在原位。
class FyDialog extends StatelessWidget {
  const FyDialog({
    super.key,
    required this.title,
    this.en,
    required this.body,
    required this.actions,
  });

  final String title;
  final String? en;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    // 两个按钮时对半分（与确认框一致）；其余靠右排，放不下就换行
    final Widget bar;
    if (actions.length == 2) {
      bar = Row(
        children: [
          Expanded(child: actions[0]),
          const SizedBox(width: 10),
          Expanded(child: actions[1]),
        ],
      );
    } else {
      bar = Wrap(
        alignment: WrapAlignment.end,
        spacing: 10,
        runSpacing: 10,
        children: actions,
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: c.panel,
          border: Border(
            top: BorderSide(color: c.rule),
            right: BorderSide(color: c.rule),
            bottom: BorderSide(color: c.rule),
            left: BorderSide(color: c.accent, width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (en != null) FyEyebrow(en!, slash: true),
            Text(
              title,
              style: FyType.disp(18, weight: 700, color: c.ink, height: 1.3),
            ),
            const SizedBox(height: 12),
            // Flexible：屏不够高时正文让位去滚动，标题与按钮不被顶出屏幕
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                ),
                child: SingleChildScrollView(child: body),
              ),
            ),
            const SizedBox(height: 18),
            bar,
          ],
        ),
      ),
    );
  }
}
