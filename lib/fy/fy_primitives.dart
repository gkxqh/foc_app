import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'fy_colors.dart';
import 'fy_marks.dart';
import 'fy_motion.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

/// 宽拉丁眉标：`// LABEL`。[accent] 是其中用强调色的那段。
class FyEyebrow extends StatelessWidget {
  const FyEyebrow(
    this.text, {
    super.key,
    this.slash = false,
    this.accent,
    this.color,
  });

  final String text;
  final bool slash;
  final String? accent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Text.rich(
      TextSpan(
        text: '${slash ? '// ' : ''}${text.toUpperCase()}',
        children: [
          if (accent != null)
            TextSpan(
              text: accent!.toUpperCase(),
              style: FyType.eyebrow(c.accentInk),
            ),
        ],
      ),
      style: FyType.eyebrow(color ?? c.dim),
    );
  }
}

/// 等宽小字：`// 本机账号` 这类带中文的眉标、编号、日期。
class FyMono extends StatelessWidget {
  const FyMono(
    this.text, {
    super.key,
    this.size = 11,
    this.spacing = 0,
    this.weight = 500,
    this.color,
    this.maxLines,
  });

  final String text;
  final double size;
  final double spacing;
  final double weight;
  final Color? color;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: FyType.mono(
      size,
      weight: weight,
      spacing: spacing,
      color: color ?? FyColors.of(context).dim,
    ),
  );
}

/// 英文眉标在上、粗体中文在下：给一个分区命名的标准写法。
class FyPair extends StatelessWidget {
  const FyPair(this.en, this.zh, {super.key, this.size = 20});

  final String en;
  final String zh;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      FyEyebrow(en, slash: true),
      const SizedBox(height: 2),
      Text(
        zh,
        style: FyType.disp(
          size,
          weight: 700,
          color: FyColors.of(context).ink,
          height: 1.3,
        ),
      ),
    ],
  );
}

/// 字标（`.brand`）：眉标 + 超大宽体英文 + 中文名。
class FyBrand extends StatelessWidget {
  const FyBrand({
    super.key,
    required this.en,
    required this.zh,
    this.eyebrow,
    this.size = 34,
  });

  final String en;
  final String zh;
  final String? eyebrow;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eyebrow != null) ...[
          FyEyebrow(eyebrow!, slash: true),
          const SizedBox(height: 14),
        ],
        // 很窄的屏幕（折叠屏外屏）上字标整体缩小，不换行也不溢出
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            en.toUpperCase(),
            maxLines: 1,
            softWrap: false,
            style: FyType.brand(c.ink, size: size),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          zh,
          style: FyType.text(18, weight: 700, color: c.ink2, height: 1.3),
        ),
      ],
    );
  }
}

/// 标签（`.ef-tag`）：等宽小字。[FyTone.accent] 是实心强调，中性是次级面板底，
/// 其余语义色是细线框。
class FyTag extends StatelessWidget {
  const FyTag(this.text, {super.key, this.tone = FyTone.neutral});

  final String text;
  final FyTone tone;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final filled = tone == FyTone.accent;
    final plain = tone == FyTone.neutral;
    final toneColor = fyToneColor(c, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        // 中性标签常落在面板里，底色用 panel2：页面底和面板底上都看得见
        color: filled
            ? c.accent
            : plain
            ? c.panel2
            : Colors.transparent,
        border: filled || plain ? null : Border.all(color: toneColor),
      ),
      child: Text(
        text,
        style: FyType.tag(
          filled
              ? c.onAccent
              : plain
              ? c.gray
              : toneColor,
          weight: filled ? 600 : 500,
        ),
      ),
    );
  }
}

/// 细线分隔，中间可以放一个标签；给 [onTap] 就是可点的折叠开关。
class FyDivider extends StatelessWidget {
  const FyDivider({super.key, this.label, this.onTap, this.expanded = false});

  final String? label;
  final VoidCallback? onTap;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    Widget line() => Expanded(
      child: ColoredBox(
        color: c.rule,
        child: const SizedBox(height: Fy.hairline, width: double.infinity),
      ),
    );
    final label = this.label;
    if (label == null) return Row(children: [line()]);
    return Row(
      children: [
        line(),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FyMono(label, spacing: 2),
                if (onTap != null) ...[
                  const SizedBox(width: 6),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: c.dim,
                  ),
                ],
              ],
            ),
          ),
        ),
        line(),
      ],
    );
  }
}

/// 面板：面板色底 + 四周细线。[accentEdge] 时左侧加一道强调边，表示“当前这块”。
/// [cut] 时左上角大切角（大卡片用；切角是「块」的语言，按钮的小切角是「点」的）。
class FyPanel extends StatelessWidget {
  const FyPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.accentEdge = false,
    this.cut = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool accentEdge;
  final bool cut;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    if (cut) {
      const shape = FyCutBorder(topLeft: Fy.cutLarge);
      return ClipPath(
        clipper: const ShapeBorderClipper(shape: shape),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: c.panel,
                  shape: shape.copyWith(
                    side: BorderSide(color: c.rule, width: Fy.hairline),
                  ),
                ),
              ),
            ),
            if (accentEdge)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: c.accent),
              ),
            Padding(
              padding: padding.add(EdgeInsets.only(left: accentEdge ? 3 : 0)),
              child: child,
            ),
          ],
        ),
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(
          top: BorderSide(color: c.rule),
          right: BorderSide(color: c.rule),
          bottom: BorderSide(color: c.rule),
          left: BorderSide(
            color: accentEdge ? c.accent : c.rule,
            width: accentEdge ? 3 : Fy.hairline,
          ),
        ),
      ),
      child: child,
    );
  }
}

/// 提示条：左缘一道色旗，后面是一句完整的话。从左擦入，不抖动。
/// 默认强调色是“要看一下”，[FyTone.danger] 才是出错。给 [onTap] 时右侧出现「重试」。
class FyNotice extends StatelessWidget {
  const FyNotice(
    this.text, {
    super.key,
    this.tone = FyTone.accent,
    this.onTap,
    this.actionLabel = '重试',
  });

  final String text;
  final FyTone tone;
  final VoidCallback? onTap;

  /// 可点时右侧的操作文字。
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final flag = fyToneColor(c, tone);
    return FyDrive(
      duration: Fy.wipe,
      curve: Fy.mech,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(
              top: BorderSide(color: c.rule),
              right: BorderSide(color: c.rule),
              bottom: BorderSide(color: c.rule),
              left: BorderSide(color: flag, width: 6),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 14,
                child: Text(
                  '!',
                  style: FyType.disp(15, weight: 700, color: flag),
                ),
              ),
              Expanded(
                child: Text(
                  text,
                  style: FyType.text(14, color: c.ink, height: 1.45),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Text(actionLabel, style: FyType.label(c.accentInk, size: 13)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 表单下的一句话消息：默认红色，[ok] 时绿色。
class FyMsg extends StatelessWidget {
  const FyMsg(this.text, {super.key, this.ok = false});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Text(
      text,
      style: FyType.text(13, color: ok ? c.ok : c.danger, height: 1.4),
    );
  }
}

/// 键值行（`.ef-kv`）：左边字段名，右边值，下面一道细线。
class FyKV extends StatelessWidget {
  const FyKV(
    this.label,
    this.value, {
    super.key,
    this.child,
    this.last = false,
  });

  final String label;
  final String? value;
  final Widget? child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.rule)),
      ),
      child: Row(
        children: [
          Text(label, style: FyType.text(14, color: c.dim)),
          const SizedBox(width: 12),
          Expanded(
            child:
                child ??
                Text(
                  value ?? '',
                  textAlign: TextAlign.right,
                  style: FyType.text(14, color: c.ink),
                ),
          ),
        ],
      ),
    );
  }
}

/// 可按下的行：细线分隔，按下或 [current] 时左缘升起一道强调条，
/// 内容右移。列表行、设置行、编号行共用。
class FyPressRow extends StatefulWidget {
  const FyPressRow({
    super.key,
    required this.child,
    this.onTap,
    this.current = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
    this.topLine = false,
    this.accentBar = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool current;

  /// 静止时的内边距；按下时左侧再加 10。
  final EdgeInsetsGeometry padding;
  final bool topLine;
  final bool accentBar;

  @override
  State<FyPressRow> createState() => _FyPressRowState();
}

class _FyPressRowState extends State<FyPressRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final on = _pressed || widget.current;
    final duration = Fy.d(context, Fy.row);
    return Semantics(
      button: widget.onTap != null,
      selected: widget.current,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (v) => setState(() => _pressed = v),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                top: widget.topLine
                    ? BorderSide(color: c.rule)
                    : BorderSide.none,
                bottom: BorderSide(color: c.rule),
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Fy.snap,
                        width: 3,
                        height: on && widget.accentBar
                            ? constraints.maxHeight
                            : 0,
                        color: c.accent,
                      ),
                    ),
                  ),
                ),
                AnimatedPadding(
                  duration: duration,
                  curve: Fy.snap,
                  padding: widget.padding.add(
                    EdgeInsets.only(left: on && widget.onTap != null ? 10 : 0),
                  ),
                  child: widget.child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 编号行（`.ef-row`）：`NO.01` + 标题 + 说明。[accentNo] 时编号用强调色。
class FyNumberedRow extends StatelessWidget {
  const FyNumberedRow({
    super.key,
    required this.no,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.accentNo = false,
  });

  final String no;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool accentNo;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPressRow(
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              no,
              style: FyType.mono(
                13,
                weight: accentNo ? 600 : 500,
                color: accentNo ? c.accentInk : c.dim,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: FyType.text(
                    14,
                    weight: 600,
                    color: c.ink,
                    height: 1.4,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: FyType.text(12, color: c.dim, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          trailing ?? Icon(Icons.arrow_forward_ios, size: 13, color: c.dim),
        ],
      ),
    );
  }
}

/// 设置行：标签 + 可选的右侧值 + 箭头。一组里第一行之后的行上方有细线。
class FyActionRow extends StatelessWidget {
  const FyActionRow(
    this.label, {
    super.key,
    this.meta,
    this.onTap,
    this.danger = false,
    this.first = false,
  });

  final String label;
  final String? meta;
  final VoidCallback? onTap;
  final bool danger;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    // 大字号/窄窗口下把 hint 放到标题下面，别让主标签被挤成「账号与安 / 全」。
    final stackMeta =
        meta != null &&
        (MediaQuery.sizeOf(context).width < 360 ||
            MediaQuery.textScalerOf(context).scale(14) > 15.5);
    return FyPressRow(
      onTap: onTap,
      topLine: !first,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: FyType.text(
                    14,
                    weight: 500,
                    color: danger ? c.danger : c.ink2,
                  ),
                ),
                if (stackMeta)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: FyMono(meta!, size: 12, maxLines: 1),
                  ),
              ],
            ),
          ),
          if (meta != null && !stackMeta) ...[
            FyMono(meta!, size: 13),
            const SizedBox(width: 8),
          ],
          Text(
            '›',
            style: FyType.disp(18, weight: 600, color: c.dim, height: 1.0),
          ),
        ],
      ),
    );
  }
}

/// 分区（`.ef-sec`）：上方细线，英文眉标 + 粗体中文标题，下面是内容。
class FySection extends StatelessWidget {
  const FySection({
    super.key,
    required this.en,
    required this.cn,
    required this.children,
    this.first = false,
    this.trailing,
  });

  final String en;
  final String cn;
  final List<Widget> children;
  final bool first;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 18, bottom: 18),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: c.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FyEyebrow(en),
              const SizedBox(width: 10),
              Text(
                cn,
                style: FyType.text(15, weight: 700, color: c.ink, height: 1.3),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// 大数字（`.ef-stat`）：打开时数字落定一次。[accent] 时用强调色。
class FyStat extends StatelessWidget {
  const FyStat(this.value, this.label, {super.key, this.accent = false});

  final String value;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FySettle(value, style: FyType.stat(accent ? c.accentInk : c.ink)),
        const SizedBox(height: 2),
        Text(
          label,
          style: FyType.eyebrow(
            c.dim,
            size: 11,
          ).copyWith(letterSpacing: 11 * 0.16),
        ),
      ],
    );
  }
}

/// 滑块选择器：一块强调色滑块移到当前项，280ms 慢起硬停。
/// 标签栏和分段控件共用。
class FySlidingSelector extends StatelessWidget {
  const FySlidingSelector({
    super.key,
    required this.count,
    required this.current,
    required this.itemBuilder,
    required this.onSelect,
    this.inset = 4,
    this.tabLine = false,
  });

  final int count;
  final int current;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final ValueChanged<int> onSelect;
  final double inset;

  /// 滑块左上角加一小段深色标记（标签栏的“当前”记号）。
  final bool tabLine;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final index = current.clamp(0, math.max(0, count - 1));
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / math.max(1, count);
        return Stack(
          children: [
            AnimatedPositioned(
              duration: Fy.d(context, Fy.wipe),
              curve: Fy.mech,
              left: width * index + inset,
              top: inset,
              bottom: inset,
              width: math.max(0, width - inset * 2),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: c.accent,
                  shape: const FyCutBorder.click(),
                ),
                child: tabLine
                    ? Stack(
                        children: [
                          Positioned(
                            left: 8,
                            top: 0,
                            width: 20,
                            height: 3,
                            child: ColoredBox(color: c.onAccent),
                          ),
                        ],
                      )
                    : null,
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < count; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        inMutuallyExclusiveGroup: true,
                        child: itemBuilder(context, i),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// 分段控件（`.tabs`）：当前段强调色填充。
class FySegmented extends StatelessWidget {
  const FySegmented({
    super.key,
    required this.options,
    required this.current,
    required this.onChanged,
  });

  final List<String> options;
  final int current;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.panel2,
        border: Border.all(color: c.rule),
      ),
      child: SizedBox(
        height: 34,
        child: FySlidingSelector(
          count: options.length,
          current: current,
          onSelect: onChanged,
          itemBuilder: (context, i) {
            final on = i == current;
            return Center(
              child: Text(
                options[i],
                style: FyType.text(
                  13,
                  weight: on ? 600 : 400,
                  color: on ? c.onAccent : c.dim,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 开关（`.switch-row input`）：44×24 的轨道，打开时强调色。
class FySwitch extends StatelessWidget {
  const FySwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final duration = Fy.d(context, const Duration(milliseconds: 120));
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: duration,
          width: 44,
          height: 24,
          padding: const EdgeInsets.all(3),
          decoration: ShapeDecoration(
            color: value ? c.accent : c.rule,
            shape: const StadiumBorder(),
          ),
          child: AnimatedAlign(
            duration: duration,
            curve: Fy.snap,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: value ? c.onAccent : c.ink,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 空状态：斜线纹里一句完整的话，有下一步就给一个操作。
class FyEmpty extends StatelessWidget {
  const FyEmpty(this.text, {
    super.key,
    this.subtitle,
    this.action,
    this.mascot,
  });

  final String text;

  /// 主文案下面的补充说明。
  final String? subtitle;
  final Widget? action;

  /// 可选吉祥物插画（一般传 MascotWidget）。留空时保持原有纯文字空态。
  /// 这里只接 Widget，避免设计系统反向依赖 mascot 模块。
  final Widget? mascot;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      decoration: BoxDecoration(border: Border.all(color: c.rule)),
      // 用细线色画底纹：只是质感，不与内容抢对比度
      child: FyHatch(
        color: c.rule,
        alpha: 0.55,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            // 收缩：放进 Center 这类有界宽松约束里时不撑满整个可用高度
            mainAxisSize: MainAxisSize.min,
            children: [
              if (mascot != null) ...[
                mascot!,
                const SizedBox(height: 10),
              ],
              Container(
                color: c.paper,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      textAlign: TextAlign.center,
                      style: FyType.text(
                        15,
                        weight: 600,
                        color: c.ink,
                        height: 1.4,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: FyType.text(12, color: c.dim, height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
              if (action != null) ...[const SizedBox(height: 14), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// 骨架屏：一块静止的斜线纹，不闪光。
class FySkeleton extends StatelessWidget {
  const FySkeleton({super.key, this.height = 16, this.width});

  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: width,
    child: FyHatch(color: FyColors.of(context).rule, alpha: 0.6),
  );
}

/// 机械进度：24 格分段条。知道进度就按格跳；不知道进度时一段格子来回走，
/// 传入进度即停。
class FyProgress extends StatefulWidget {
  const FyProgress({super.key, this.value});

  /// 0 到 1；为空表示不知道进度。
  final double? value;

  @override
  State<FyProgress> createState() => _FyProgressState();
}

class _FyProgressState extends State<FyProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  bool _wired = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wired) return;
    _wired = true;
    if (Fy.d(context, const Duration(milliseconds: 1)) == Duration.zero) return;
    if (widget.value == null) _sweep.repeat();
  }

  @override
  void didUpdateWidget(FyProgress old) {
    super.didUpdateWidget(old);
    if (widget.value == null && !_sweep.isAnimating) {
      _sweep.repeat();
    } else if (widget.value != null && _sweep.isAnimating) {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    const cells = 24;
    final value = widget.value;
    final lit = value == null ? 0 : (value * cells).floor().clamp(0, cells);
    return Semantics(
      label: '进度',
      value: value == null ? null : '${(value * 100).round()}%',
      child: AnimatedBuilder(
        animation: _sweep,
        builder: (context, _) {
          // 未知进度：6 格宽的一段从左走到右，再从头开始
          final head = value == null ? (_sweep.value * (cells + 6)).floor() : 0;
          return Row(
            children: [
              for (var i = 0; i < cells; i++)
                Expanded(
                  child: Container(
                    height: 10,
                    margin: EdgeInsets.only(right: i == cells - 1 ? 0 : 2),
                    color: value != null
                        ? (i < lit ? c.accent : c.rule)
                        : (i < head && i >= head - 6 ? c.accent : c.rule),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 头像：默认常规圆形，没图（或加载失败）时显示首字。
///
/// [square] 用不切角的方框（“我的”身份卡用这个）；
/// [logoFallback] 为真且没有头像时显示主题色的飞扬 logo，
/// 为假时显示 [fallback] 首字。
class FyAvatar extends StatelessWidget {
  const FyAvatar({
    super.key,
    this.image,
    this.fallback = '',
    this.size = 68,
    this.square = false,
    this.logoFallback = false,
  });

  final ImageProvider? image;
  final String fallback;
  final double size;
  final bool square;
  final bool logoFallback;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final Widget placeholder;
    if (logoFallback) {
      // fy_logo_dark 是深色图形（浅色主题用），fy_logo_light 是白色图形（深色主题用）
      final logo = Theme.of(context).brightness == Brightness.dark
          ? 'assets/preview/fy_logo_light.png'
          : 'assets/preview/fy_logo_dark.png';
      placeholder = Center(
        child: Padding(
          padding: EdgeInsets.all(size * 0.14),
          child: Image.asset(
            logo,
            width: size * 0.72,
            fit: BoxFit.contain,
            // 万一资源缺失退回首字，不让头像位开天窗
            errorBuilder: (context, error, stackTrace) => Text(
              fallback.isEmpty ? '飞' : fallback.characters.first.toUpperCase(),
              style: FyType.disp(size * 0.56, weight: 700, color: c.accentInk),
            ),
          ),
        ),
      );
    } else {
      final letter = fallback.isEmpty
          ? '飞'
          : fallback.characters.first.toUpperCase();
      placeholder = Center(
        child: Text(
          letter,
          style: FyType.disp(size * 0.56, weight: 700, color: c.accentInk),
        ),
      );
    }
    final shape = square ? BoxShape.rectangle : BoxShape.circle;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: shape,
        border: Border.all(color: c.rule, width: Fy.hairline),
      ),
      child: ClipRect(
        child: Container(
          color: c.panel,
          child: image == null
              ? placeholder
              : Image(
                  image: image!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => placeholder,
                ),
        ),
      ),
    );
  }
}
