import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_app/widgets/avatar_widget.dart';
import '../../test_helpers/test_utils.dart';

void main() {
  group('AvatarWidget', () {
    testWidgets('应该显示用户头像', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(
          const AvatarWidget(
            nickname: '测试用户',
            radius: 20,
          ),
        ),
      );

      // 检查头像是否显示
      expect(find.text('测'), findsOneWidget);
    });

    testWidgets('应该显示默认头像当没有提供头像URL时', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(
          const AvatarWidget(
            nickname: '测试用户',
            radius: 20,
          ),
        ),
      );

      // 应该显示昵称的首字符
      expect(find.text('测'), findsOneWidget);
    });

    testWidgets('应该使用正确的半径', (WidgetTester tester) async {
      await tester.pumpWidget(
        TestUtils.createTestWidget(
          const AvatarWidget(
            nickname: '测试用户',
            radius: 30,
          ),
        ),
      );

      // 检查头像大小
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.radius, equals(30));
    });
  });
}

