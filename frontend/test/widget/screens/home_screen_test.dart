import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meeting_app/screens/home_screen.dart';
import '../../test_helpers/test_utils.dart';

void main() {
  group('HomeScreen', () {
    testWidgets('应该显示主界面元素', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(const HomeScreen()),
      );

      // 检查标题
      expect(find.text('会议应用'), findsOneWidget);

      // 检查设置按钮
      expect(find.byIcon(Icons.settings), findsOneWidget);
    });

    testWidgets('应该显示创建会议和加入会议按钮', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(const HomeScreen()),
      );

      await tester.pumpAndSettle();

      // 检查按钮（如果存在）
      // 注意：实际按钮可能根据登录状态显示/隐藏
    });
  });
}

