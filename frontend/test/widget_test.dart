import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meeting_app/main.dart';

/// 示例 Widget 测试
/// 
/// 这是一个基础的 Widget 测试示例，用于验证应用的基本功能。
/// 更多测试请参考 test/ 目录下的其他测试文件。
void main() {
  group('应用基础测试', () {
    testWidgets('应用应该正常启动', (WidgetTester tester) async {
      // 构建应用
      await tester.pumpWidget(
        const ProviderScope(
          child: MyApp(),
        ),
      );

      // 等待应用初始化
      await tester.pumpAndSettle();

      // 验证应用已启动
      // 注意：根据登录状态，可能显示登录界面或主界面
      expect(find.byType(MaterialApp), findsOneWidget);
    });

    testWidgets('应该能够找到主要组件', (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MyApp(),
        ),
      );

      await tester.pumpAndSettle();

      // 验证应用结构
      expect(find.byType(MaterialApp), findsOneWidget);
    });
  });
}
