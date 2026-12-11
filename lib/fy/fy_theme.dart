import 'package:flutter/material.dart';

import 'fy_colors.dart';
import 'fy_marks.dart';
import 'fy_motion.dart';
import 'fy_tokens.dart';
import 'fy_type.dart';

/// 主题：`FyTheme.light()` / `FyTheme.dark()`。
///
/// 一部分设置是给还没迁到设计系统的旧页面用的：让它们手里的 Material
/// 组件（卡片、按钮、输入框、顶栏）直接长成新风格的形状，页面迁完后可以收掉。
class FyTheme {
  const FyTheme._();

  static ThemeData light() => _build(Brightness.light, FyColors.light);

  static ThemeData dark() => _build(Brightness.dark, FyColors.dark);

  static ThemeData _build(Brightness brightness, FyColors c) {
    final isDark = brightness == Brightness.dark;
    const clickShape = FyCutBorder.click();
    const padding = EdgeInsets.symmetric(horizontal: 22, vertical: 12);
    final pressOverlay = c.ink.withValues(alpha: 0.08);
    const systemTransitions = PageTransitionsTheme();

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // 面板透明，底色和方格由 app 外层的 FyGround 统一画
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: c.panel,
      // 不用涟漪：按钮按下是擦入，列表行按下是色条落下
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: c.accent,
            brightness: brightness,
          ).copyWith(
            // 主色是墨色而不是强调色：光标、复选框、进度这些画线的地方用强调色
            // 会在浅色纸面上看不见，强调色由 fy 组件自己上
            primary: c.ink,
            onPrimary: c.paper,
            secondary: c.accent,
            onSecondary: c.onAccent,
            error: c.danger,
            onError: c.paper,
            surface: c.panel,
            onSurface: c.ink,
            onSurfaceVariant: c.dim,
            outline: c.rule,
            outlineVariant: c.rule,
            surfaceContainerLowest: c.panel,
            surfaceContainerLow: c.panel,
            surfaceContainer: c.panel,
            surfaceContainerHigh: c.panel2,
            surfaceContainerHighest: c.panel2,
          ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.ink,
        selectionColor: c.accent.withValues(alpha: 0.5),
        selectionHandleColor: c.ink,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FyShutterTransitionsBuilder(),
          TargetPlatform.windows: FyShutterTransitionsBuilder(),
          TargetPlatform.linux: FyShutterTransitionsBuilder(),
          // iOS / macOS 保留系统转场和侧滑返回手势
          TargetPlatform.iOS: systemTransitions.builders[TargetPlatform.iOS]!,
          TargetPlatform.macOS:
              systemTransitions.builders[TargetPlatform.macOS]!,
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: isDark ? FySystemUi.dark : FySystemUi.light,
        titleTextStyle: FyType.disp(18, weight: 600, color: c.ink, height: 1.2),
        iconTheme: IconThemeData(color: c.ink, size: 22),
        actionsIconTheme: IconThemeData(color: c.ink2, size: 22),
        shape: Border(bottom: BorderSide(color: c.rule)),
      ),
      cardTheme: CardThemeData(
        color: c.panel,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: FyCutBorder.click(side: BorderSide(color: c.rule, width: 2)),
        clipBehavior: Clip.antiAlias,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          disabledBackgroundColor: c.accent.withValues(alpha: 0.4),
          disabledForegroundColor: c.onAccent,
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          overlayColor: pressOverlay,
          shape: clickShape,
          padding: padding,
          minimumSize: const Size(0, Fy.touch),
          textStyle: FyType.label(c.onAccent),
          iconColor: c.onAccent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.ink2,
          overlayColor: pressOverlay,
          side: BorderSide(color: c.rule),
          shape: clickShape,
          padding: padding,
          minimumSize: const Size(0, Fy.touch),
          textStyle: FyType.label(c.ink2),
          iconColor: c.ink2,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accentInk,
          overlayColor: pressOverlay,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          textStyle: FyType.label(c.accentInk),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.ink2,
          highlightColor: Colors.transparent,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.inputBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.rule),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.rule),
        ),
        // 聚焦 = 线框消失，只留底部 2px 强调线（endfield 规则，不叠加线框）
        focusedBorder: UnderlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.danger),
        ),
        focusedErrorBorder: UnderlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: c.danger, width: 2),
        ),
        labelStyle: FyType.text(13, color: c.dim),
        hintStyle: FyType.text(14, color: c.dim),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      dividerTheme: DividerThemeData(color: c.rule, thickness: Fy.hairline),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.panel,
        contentTextStyle: FyType.text(14, color: c.ink),
        actionTextColor: c.accentInk,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: c.rule),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: c.rule),
        ),
        titleTextStyle: FyType.disp(18, weight: 600, color: c.ink, height: 1.3),
        contentTextStyle: FyType.text(14, color: c.ink2, height: 1.5),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: c.rule),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        side: BorderSide(color: c.dim),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.accent
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(c.onAccent),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.onAccent : c.ink,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? c.accent : c.rule,
        ),
        trackOutlineColor: const WidgetStatePropertyAll<Color?>(
          Colors.transparent,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accentInk,
        linearTrackColor: c.rule,
        circularTrackColor: c.rule,
      ),
      extensions: [c],
    );
  }
}
