import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fy_button.dart';
import 'fy_colors.dart';
import 'fy_marks.dart';
import 'fy_overlays.dart';
import 'fy_primitives.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

/// 输入框外壳：未聚焦是四周 1px 细线；聚焦时线框消失，只留底部 2px 强调线
/// （endfield 规则：聚焦是「替换」线框而不是叠加，避免双层框）。
/// 输入框、选择器、搜索框共用。
class FyFieldBox extends StatelessWidget {
  const FyFieldBox({
    super.key,
    required this.child,
    this.focused = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  });

  final Widget child;
  final bool focused;
  final VoidCallback? onTap;

  /// 外壳自带最小高度，触控区不低于 44
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Fy.d(context, Fy.press),
          curve: Fy.snap,
          constraints: const BoxConstraints(minHeight: 46),
          padding: padding,
          decoration: BoxDecoration(
            color: c.inputBg,
            border: focused
                ? Border(
                    top: BorderSide(color: Colors.transparent),
                    left: BorderSide(color: Colors.transparent),
                    right: BorderSide(color: Colors.transparent),
                    bottom: BorderSide(color: c.accent, width: 2),
                  )
                : Border.all(color: c.rule),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 输入框。[label] 在上，[helper] 在下；有 [error] 时显示错误并替换说明。
class FyField extends StatefulWidget {
  const FyField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.error,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.textInputAction,
    this.prefix,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helper;
  final String? error;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final Widget? prefix;
  final bool enabled;

  @override
  State<FyField> createState() => _FyFieldState();
}

class _FyFieldState extends State<FyField> {
  final _focus = FocusNode();
  final _owned = TextEditingController();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_syncFocus);
  }

  void _syncFocus() => setState(() => _focused = _focus.hasFocus);

  @override
  void dispose() {
    _focus
      ..removeListener(_syncFocus)
      ..dispose();
    _owned.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final error = widget.error;
    final multi = widget.maxLines > 1;
    final helper = error ?? widget.helper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: FyType.text(14, weight: 500, color: c.ink2),
          ),
          const SizedBox(height: 8),
        ],
        FyFieldBox(
          focused: _focused,
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: multi ? 10 : 12,
          ),
          child: Row(
            crossAxisAlignment: multi
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (widget.prefix != null) ...[
                IconTheme(
                  data: IconThemeData(color: c.dim, size: 20),
                  child: widget.prefix!,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: widget.controller ?? _owned,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  keyboardType:
                      widget.keyboardType ??
                      (multi ? TextInputType.multiline : null),
                  textInputAction:
                      widget.textInputAction ??
                      (multi ? TextInputAction.newline : TextInputAction.done),
                  inputFormatters: widget.inputFormatters,
                  maxLines: widget.maxLines,
                  maxLength: widget.maxLength,
                  onChanged: widget.onChanged,
                  cursorColor: c.accent,
                  style: FyType.text(
                    15,
                    color: c.ink,
                    height: multi ? 1.5 : 1.3,
                  ),
                  decoration: InputDecoration.collapsed(
                    hintText: widget.hint,
                    hintStyle: FyType.text(15, color: c.dim, height: 1.3),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: 6),
          Text(
            helper,
            style: FyType.text(
              12,
              color: error != null ? c.danger : c.dim,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }
}

/// 选择器：外观同输入框，点开是一个底部选项面板。
class FySelect extends StatelessWidget {
  const FySelect({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.error,
  });

  final String label;
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final error = this.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: FyType.text(14, weight: 500, color: c.ink2)),
        const SizedBox(height: 8),
        FyFieldBox(
          onTap: () async {
            final picked = await showFySheet<String>(
              context,
              en: 'SELECT',
              title: label,
              children: [
                Builder(
                  builder: (sheetContext) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final option in options)
                        FyPressRow(
                          current: option == value,
                          onTap: () => Navigator.of(sheetContext).pop(option),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  option,
                                  style: FyType.text(
                                    15,
                                    weight: option == value ? 600 : 400,
                                    color: c.ink,
                                  ),
                                ),
                              ),
                              if (option == value) const FyTag('当前'),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
            if (picked != null) onChanged(picked);
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FyType.text(15, color: c.ink),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.unfold_more, size: 18, color: c.dim),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error, style: FyType.text(12, color: c.danger, height: 1.4)),
        ],
      ],
    );
  }
}

/// 复选框：小方框，勾上时强调色填充。
class FyCheckbox extends StatelessWidget {
  const FyCheckbox({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Semantics(
      checked: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: SizedBox(
          width: 20,
          height: 20,
          child: AnimatedContainer(
            duration: Fy.d(context, Fy.press),
            curve: Fy.snap,
            decoration: BoxDecoration(
              color: value ? c.accent : Colors.transparent,
              border: Border.all(color: value ? c.accent : c.gray),
            ),
            child: value
                ? Icon(Icons.check, size: 16, color: c.onAccent)
                : null,
          ),
        ),
      ),
    );
  }
}

/// 复选行：整行可点，左侧复选框，右侧说明。
class FyCheckRow extends StatelessWidget {
  const FyCheckRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.child,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => onChanged(!value),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                FyCheckbox(value: value, onChanged: onChanged),
                const SizedBox(width: 12),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 筛选片：右上小切角。选中是强调色填充，未选中是细线框。
class FyChip extends StatelessWidget {
  const FyChip(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(!selected),
        child: AnimatedContainer(
          duration: Fy.d(context, Fy.press),
          curve: Fy.snap,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: ShapeDecoration(
            color: selected ? c.accent : c.panel,
            shape: const FyCutBorder(topRight: 6),
          ),
          foregroundDecoration: ShapeDecoration(
            shape: FyCutBorder(
              topRight: 6,
              side: BorderSide(color: selected ? c.accent : c.rule, width: 2),
            ),
          ),
          // widthFactor 让芯片按文字收缩：放进拉伸列、Wrap 都不会被撑满整行
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: FyType.text(
                13,
                weight: selected ? 600 : 400,
                color: selected ? c.onAccent : c.ink2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 搜索框：左侧放大镜，有内容时右侧出现清空。
class FySearchField extends StatefulWidget {
  const FySearchField({
    super.key,
    required this.onChanged,
    this.hint = '搜索',
    this.controller,
    this.autofocus = false,
  });

  final ValueChanged<String> onChanged;
  final String hint;
  final TextEditingController? controller;
  final bool autofocus;

  @override
  State<FySearchField> createState() => _FySearchFieldState();
}

class _FySearchFieldState extends State<FySearchField> {
  final _focus = FocusNode();
  final _owned = TextEditingController();
  TextEditingController? _listened;
  bool _focused = false;

  TextEditingController get _controller => widget.controller ?? _owned;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_syncFocus);
    _listenTo(_controller);
  }

  @override
  void didUpdateWidget(FySearchField old) {
    super.didUpdateWidget(old);
    // 外部传入的控制器换了：改听新的
    if (old.controller != widget.controller) _listenTo(_controller);
  }

  void _listenTo(TextEditingController controller) {
    _listened?.removeListener(_rebuild);
    _listened = controller..addListener(_rebuild);
  }

  void _syncFocus() => setState(() => _focused = _focus.hasFocus);

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _focus
      ..removeListener(_syncFocus)
      ..dispose();
    _owned
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final controller = _controller;
    return FyFieldBox(
      focused: _focused,
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Icon(Icons.search, size: 20, color: c.dim),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              onChanged: widget.onChanged,
              cursorColor: c.accent,
              textInputAction: TextInputAction.search,
              style: FyType.text(15, color: c.ink, height: 1.3),
              decoration: InputDecoration.collapsed(
                hintText: widget.hint,
                hintStyle: FyType.text(15, color: c.dim, height: 1.3),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            FyIconButton(
              icon: Icons.close,
              label: '清空',
              size: 18,
              onTap: () {
                controller.clear();
                widget.onChanged('');
              },
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// 日期选择：底部面板里三个滚轮（年 / 月 / 日）。
/// [first]、[last] 是可选范围的两端，只精确到日。
Future<DateTime?> showFyDatePicker(
  BuildContext context, {
  required DateTime initial,
  DateTime? first,
  DateTime? last,
}) {
  final now = DateTime.now();
  final min = _dayOnly(first ?? DateTime(2010));
  final max = _dayOnly(last ?? now);
  var year = initial.year.clamp(min.year, max.year);
  var month = initial.month;
  var day = initial.day;

  return showFySheet<DateTime>(
    context,
    en: 'DATE',
    title: '选择日期',
    children: [
      StatefulBuilder(
        builder: (context, setState) {
          // 落在范围两端的那一年里，月份和日子也受范围限制
          final firstMonth = year == min.year ? min.month : 1;
          final lastMonth = year == max.year ? max.month : 12;
          final m = month.clamp(firstMonth, lastMonth);
          final firstDay = year == min.year && m == min.month ? min.day : 1;
          final lastDay = year == max.year && m == max.month
              ? max.day
              : DateTime(year, m + 1, 0).day;
          final d = day.clamp(firstDay, lastDay);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: FyColors.of(context).panel2,
                      border: Border.symmetric(
                        horizontal: BorderSide(
                          color: FyColors.of(context).rule,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 180,
                    child: Row(
                      children: [
                        Expanded(
                          child: _FyWheel(
                            key: ValueKey(min.year * 10000 + max.year),
                            labels: [
                              for (var y = min.year; y <= max.year; y++) '$y',
                            ],
                            index: year - min.year,
                            suffix: '年',
                            onChanged: (i) =>
                                setState(() => year = min.year + i),
                          ),
                        ),
                        Expanded(
                          child: _FyWheel(
                            key: ValueKey(firstMonth * 100 + lastMonth),
                            labels: [
                              for (var mo = firstMonth; mo <= lastMonth; mo++)
                                '$mo',
                            ],
                            index: m - firstMonth,
                            suffix: '月',
                            onChanged: (i) =>
                                setState(() => month = firstMonth + i),
                          ),
                        ),
                        Expanded(
                          child: _FyWheel(
                            key: ValueKey(firstDay * 100 + lastDay),
                            labels: [
                              for (var da = firstDay; da <= lastDay; da++)
                                '$da',
                            ],
                            index: d - firstDay,
                            suffix: '日',
                            onChanged: (i) =>
                                setState(() => day = firstDay + i),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FyButton(
                      '取消',
                      kind: FyButtonKind.ghost,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FyButton(
                      '确定',
                      onPressed: () =>
                          Navigator.of(context).pop(DateTime(year, m, d)),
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

DateTime _dayOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// 一个滚轮。数字用等宽字体，右侧跟一个很小的单位字。
class _FyWheel extends StatefulWidget {
  const _FyWheel({
    super.key,
    required this.labels,
    required this.index,
    required this.suffix,
    required this.onChanged,
  });

  final List<String> labels;

  /// 初始停在哪一项
  final int index;
  final String suffix;
  final ValueChanged<int> onChanged;

  @override
  State<_FyWheel> createState() => _FyWheelState();
}

class _FyWheelState extends State<_FyWheel> {
  late final _controller = FixedExtentScrollController(
    initialItem: widget.index.clamp(0, widget.labels.length - 1),
  );
  late int _current = widget.index.clamp(0, widget.labels.length - 1);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return ListWheelScrollView.useDelegate(
      controller: _controller,
      itemExtent: 40,
      diameterRatio: 2.2,
      perspective: 0.003,
      overAndUnderCenterOpacity: 0.3,
      onSelectedItemChanged: (i) {
        setState(() => _current = i);
        widget.onChanged(i);
      },
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: widget.labels.length,
        builder: (context, i) {
          final on = i == _current;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                widget.labels[i],
                style: FyType.mono(
                  on ? 20 : 17,
                  weight: on ? 600 : 400,
                  color: on ? c.ink : c.dim,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                widget.suffix,
                style: FyType.text(11, color: on ? c.ink : c.dim, height: 1),
              ),
            ],
          );
        },
      ),
    );
  }
}
