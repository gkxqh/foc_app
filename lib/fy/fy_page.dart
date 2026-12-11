import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fy_bars.dart';
import 'fy_button.dart';
import 'fy_colors.dart';
import 'fy_primitives.dart';
import 'fy_type.dart';

/// 二级页面的框架：顶栏（能返回时自带返回键）+ 正文 + 可选的底部操作区。
/// 页面不铺底色，全局的方格底纹透上来。
class FyPage extends StatelessWidget {
  const FyPage({
    super.key,
    required this.en,
    required this.title,
    required this.body,
    this.actions = const [],
    this.footer,
    this.titleSize = 20,
  });

  final String en;
  final String title;
  final Widget body;
  final List<Widget> actions;

  /// 固定在底部、让开系统手势区的操作区
  final Widget? footer;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final footer = this.footer;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: FySystemUi.of(context),
      child: Scaffold(
        body: SafeArea(
          bottom: footer == null,
          child: Column(
            children: [
              FyTopBar(
                en: en,
                title: title,
                size: titleSize,
                leading: ModalRoute.of(context)?.canPop == true
                    ? FyIconButton(
                        icon: Icons.arrow_back,
                        label: '返回',
                        onTap: () => Navigator.maybePop(context),
                      )
                    : null,
                actions: actions,
              ),
              Expanded(child: body),
            ],
          ),
        ),
        bottomNavigationBar: footer == null
            ? null
            : Material(
                color: c.panel,
                child: SafeArea(
                  top: false,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: c.rule)),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 860),
                        child: footer,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 页面正文：居中限宽的一列，可滚动。[onRefresh] 给了就支持下拉刷新。
class FyBody extends StatelessWidget {
  const FyBody({
    super.key,
    required this.children,
    this.maxWidth = 720,
    this.onRefresh,
    this.controller,
    this.padding,
  });

  final List<Widget> children;
  final double maxWidth;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final list = ListView(
      controller: controller,
      padding:
          padding ??
          EdgeInsets.fromLTRB(
            16,
            16,
            16,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
      children: children,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: onRefresh == null
            ? list
            : RefreshIndicator(
                onRefresh: onRefresh!,
                color: c.accent,
                backgroundColor: c.panel,
                child: list,
              ),
      ),
    );
  }
}

/// 步骤条：一排方节点用细线连起来。走到的是强调色，没走到的是细线色；
/// [abnormalLast] 且停在最后一步时，末节点转危险色（取消、强制关闭）。
class FySteps extends StatelessWidget {
  const FySteps({
    super.key,
    required this.labels,
    required this.current,
    this.abnormalLast = false,
  });

  final List<String> labels;

  /// 当前走到第几步（从 0 数）
  final int current;
  final bool abnormalLast;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final n = labels.length;
    final cur = current.clamp(0, math.max(0, n - 1));
    final abnormal = abnormalLast && cur == n - 1;

    Color nodeColor(int i) => switch ((i < cur, i == cur)) {
      (true, false) ||
      (false, true) => abnormal && i == cur ? c.danger : c.accent,
      _ => c.panel,
    };
    Color lineColor(int i) =>
        i <= cur ? (abnormal ? c.danger : c.accent) : c.rule;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < n; i++)
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                const size = 16.0;
                final half = box.maxWidth / 2;
                final ink = nodeColor(i) == c.panel ? c.gray : c.onAccent;
                return Stack(
                  children: [
                    if (i > 0)
                      Positioned(
                        left: 0,
                        top: size / 2,
                        width: half,
                        height: 1,
                        child: ColoredBox(color: lineColor(i)),
                      ),
                    if (i < n - 1)
                      Positioned(
                        right: 0,
                        top: size / 2,
                        width: half,
                        height: 1,
                        child: ColoredBox(color: lineColor(i + 1)),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: Column(
                        children: [
                          Container(
                            width: size,
                            height: size,
                            decoration: ShapeDecoration(
                              color: nodeColor(i),
                              shape: Border.all(
                                color: i > cur ? c.gray : nodeColor(i),
                              ),
                            ),
                            child: i < cur
                                ? Icon(Icons.check, size: 12, color: ink)
                                : i == cur
                                ? Center(
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      color: ink,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 10),
                          // 步骤编号是结构标注：黄
                          FyMono('0${i + 1}', size: 10, color: c.mark),
                          const SizedBox(height: 2),
                          Text(
                            labels[i],
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FyType.text(
                              12,
                              weight: i <= cur ? 600 : 400,
                              color: i <= cur
                                  ? (abnormal && i == cur ? c.danger : c.ink)
                                  : c.dim,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
