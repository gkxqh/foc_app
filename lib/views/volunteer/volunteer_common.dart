import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import '../auth/login_page.dart';

/// 绑定门户服务到 App 当前飞扬会话（Bearer 现取、401 由主会话续期）。
void bindVolunteerAuth(AuthProvider auth) {
  VolunteerService.instance.bind(
    token: () => auth.authToken,
    refresh: () async {
      if (!auth.isJwtAccount) return false;
      try {
        return await auth.refreshAccessToken();
      } catch (_) {
        return false;
      }
    },
  );
}

String fmtPoints(double v) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  final s = v.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

String fmtSignedPoints(double v) => v > 0 ? '+${fmtPoints(v)}' : fmtPoints(v);

FyTone statusTone(VolunteerApplicationStatus s) => switch (s) {
  VolunteerApplicationStatus.approved => FyTone.ok,
  VolunteerApplicationStatus.rejected => FyTone.danger,
  VolunteerApplicationStatus.pending => FyTone.info,
  VolunteerApplicationStatus.review => FyTone.work,
  VolunteerApplicationStatus.waiting => FyTone.warn,
  VolunteerApplicationStatus.canceled => FyTone.neutral,
  _ => FyTone.neutral,
};

String resultMessage(VolunteerResult<dynamic> r, {String fallback = '操作失败，请稍后重试'}) =>
    (r.message == null || r.message!.isEmpty) ? fallback : r.message!;

/// 页面通用未登录/错误/加载骨架，避免各页重复状态文案。
Widget volunteerNeedLogin(
  BuildContext context, {
  String title = '请先登录飞扬账号',
  String subtitle = '请使用飞扬统一身份认证登录后再操作。',
  VoidCallback? onLoggedIn,
}) =>
    FyBody(
      children: [
        const SizedBox(height: 12),
        FyEmpty(
          title,
          subtitle: subtitle,
          action: FyButton(
            '去登录',
            icon: Icons.login,
            onPressed: () async {
              await pushFyPage<void>(context, const LoginPage());
              if (context.mounted) onLoggedIn?.call();
            },
          ),
        ),
      ],
    );

Widget volunteerError(void Function() retry, String message) => FyBody(
  children: [
    const SizedBox(height: 12),
    FyEmpty(
      '加载失败',
      subtitle: message.isEmpty ? '请检查网络后重试。' : message,
      action: FyButton('重试', icon: Icons.refresh, onPressed: retry),
    ),
  ],
);

void volunteerToast(BuildContext context, String msg, {bool error = false}) {
  showFyToast(context, msg, tone: error ? FyTone.warn : FyTone.ok);
}

String dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<bool> volunteerConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确认',
  bool danger = false,
}) async {
  final ok = await showFyDialog<bool>(
    context,
    builder: (ctx) => FyDialog(
      en: 'CONFIRM',
      title: title,
      body: Text(message, style: FyType.text(14, color: FyColors.of(ctx).ink2, height: 1.5)),
      actions: [
        FyButton('取消', kind: FyButtonKind.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
        FyButton(
          confirmLabel,
          kind: danger ? FyButtonKind.danger : FyButtonKind.primary,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return ok == true;
}

