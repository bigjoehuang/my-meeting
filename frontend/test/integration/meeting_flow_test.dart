import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:meeting_app/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('会议流程测试', () {
    testWidgets('创建会议并加入', (WidgetTester tester) async {
      // 启动应用
      app.main();
      await tester.pumpAndSettle();

      // 注意：集成测试需要真实的后端服务
      // 这里只提供测试框架，实际测试需要：
      // 1. 确保后端服务正在运行
      // 2. 先登录
      // 3. 创建会议
      // 4. 验证会议创建成功
      // 5. 验证自动加入会议
    });

    testWidgets('通过邀请码加入会议', (WidgetTester tester) async {
      // 启动应用
      app.main();
      await tester.pumpAndSettle();

      // 注意：集成测试需要真实的后端服务
      // 这里只提供测试框架，实际测试需要：
      // 1. 确保后端服务正在运行
      // 2. 先登录
      // 3. 输入邀请码
      // 4. 加入会议
      // 5. 验证加入成功
    });

    testWidgets('离开会议', (WidgetTester tester) async {
      // 启动应用
      app.main();
      await tester.pumpAndSettle();

      // 注意：集成测试需要真实的后端服务
      // 这里只提供测试框架，实际测试需要：
      // 1. 确保后端服务正在运行
      // 2. 先加入会议
      // 3. 点击离开会议按钮
      // 4. 验证离开成功
    });
  });
}


