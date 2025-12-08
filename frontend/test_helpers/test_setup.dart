import 'package:flutter_test/flutter_test.dart';

/// 测试设置
class TestSetup {
  /// 初始化测试环境
  static void initialize() {
    // 设置测试超时时间
    TestWidgetsFlutterBinding.ensureInitialized();
  }

  /// 清理测试环境
  static void cleanup() {
    // 清理测试资源
  }
}


