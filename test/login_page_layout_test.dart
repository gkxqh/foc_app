import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/providers/auth_provider.dart';
import 'package:foc_app/views/auth/login_page.dart';

void main() {
  testWidgets('登录页对齐 IdP：统一账号三页签与「旧版登录」下线提示', (tester) async {
    SharedPreferences.setMockInitialValues({
      'privacy_agreed': true,
      'remember_enabled': false,
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pump();

    // 统一账号入口：手机号 / 邮箱 / 扫码三个页签
    expect(find.text('手机号'), findsOneWidget);
    expect(find.text('邮箱'), findsOneWidget);
    expect(find.text('扫码'), findsOneWidget);
    expect(find.text('手机号码'), findsOneWidget);
    expect(find.text('未注册的手机号验证后将自动创建账号'), findsOneWidget);

    // 折叠区更名为「旧版登录」，提示默认收起
    expect(find.text('旧版登录'), findsOneWidget);
    expect(find.text('其他方式'), findsNothing);
    expect(
      find.text('此方式将在后续版本中下线，请及时迁移至统一飞扬账号'),
      findsNothing,
    );

    await tester.ensureVisible(find.text('旧版登录'));
    await tester.pump();
    await tester.tap(find.text('旧版登录'));
    await tester.pump();

    expect(
      find.text('此方式将在后续版本中下线，请及时迁移至统一飞扬账号'),
      findsOneWidget,
    );
    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.text('手机号注册'), findsOneWidget);

    // 切到邮箱页签：输入框标签与说明跟随切换
    await tester.tap(find.text('邮箱'));
    await tester.pump();
    expect(find.text('飞扬邮箱'), findsOneWidget);
    expect(find.text('邮箱需先绑定飞扬账号'), findsOneWidget);
  });
}
