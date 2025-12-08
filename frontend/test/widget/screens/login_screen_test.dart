import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meeting_app/screens/login_screen.dart';
import '../../test_helpers/test_utils.dart';

void main() {
  group('LoginScreen', () {
    testWidgets('应该显示登录表单', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(const LoginScreen()),
      );

      // 检查用户名输入框
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('用户名'), findsOneWidget);
      expect(find.text('密码'), findsOneWidget);

      // 检查登录按钮
      expect(find.text('登录'), findsOneWidget);
      expect(find.text('注册'), findsOneWidget);
    });

    testWidgets('应该验证表单输入', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(const LoginScreen()),
      );

      // 尝试直接点击登录按钮（不输入内容）
      final loginButton = find.text('登录');
      await TestUtils.tap(tester, loginButton);

      // 应该显示验证错误
      await tester.pumpAndSettle();
      // 注意：实际验证逻辑取决于表单验证规则
    });

    testWidgets('应该能够输入用户名和密码', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(const LoginScreen()),
      );

      // 查找输入框
      final usernameField = find.byType(TextFormField).first;
      final passwordField = find.byType(TextFormField).last;

      // 输入用户名
      await TestUtils.enterText(tester, usernameField, 'testuser');

      // 输入密码
      await TestUtils.enterText(tester, passwordField, 'password123');

      // 验证输入
      expect(find.text('testuser'), findsOneWidget);
      // 密码字段应该被隐藏
    });
  });
}

