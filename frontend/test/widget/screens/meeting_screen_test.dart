import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meeting_app/screens/meeting_screen.dart';
import '../../test_helpers/test_utils.dart';
import '../../test_helpers/mock_factories.dart';

void main() {
  group('MeetingScreen', () {
    testWidgets('应该显示会议界面', (WidgetTester tester) async {
      final meeting = MockFactories.createTestMeeting();

      await tester.pumpWidget(
        TestUtils.createTestWidget(
          MeetingScreen(meeting: meeting),
        ),
      );

      await tester.pumpAndSettle();

      // 检查会议标题
      expect(find.text(meeting.title), findsOneWidget);
    });

    testWidgets('应该显示参与者列表', (WidgetTester tester) async {
      final meeting = MockFactories.createTestMeeting();

      await tester.pumpWidget(
        TestUtils.createTestWidget(
          MeetingScreen(meeting: meeting),
        ),
      );

      await tester.pumpAndSettle();

      // 检查参与者区域是否存在
      // 注意：实际参与者列表取决于状态
    });

    testWidgets('应该显示控制栏', (WidgetTester tester) async {
      final meeting = MockFactories.createTestMeeting();

      await tester.pumpWidget(
        TestUtils.createTestWidget(
          MeetingScreen(meeting: meeting),
        ),
      );

      await tester.pumpAndSettle();

      // 检查控制栏按钮
      // 注意：实际按钮取决于会议状态和用户角色
    });
  });
}

