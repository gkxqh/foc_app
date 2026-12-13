import 'package:flutter/material.dart';

/// 飞扬娘 v3 色板（读设计稿取值）。
/// 与 FyColors 的主题色并存：这些是角色自身的固有色，不随主题变化。
/// 绿色鼻贴只作角色强调，不得用作状态色（状态色用 FyColors.ok / warn）。
abstract final class FyMascotColors {
  static const Color vermilion = Color(0xFFE8452C);
  static const Color crimson = Color(0xFFB81D24);
  static const Color gloay = Color(0xFF3A3A3A);
  static const Color armorWhite = Color(0xFFE8E8E8);
  static const Color skin = Color(0xFFF2CDB8);
  static const Color eye = Color(0xFF7A4A2A);
  static const Color nosePatch = Color(0xFFA8D44A);
}
