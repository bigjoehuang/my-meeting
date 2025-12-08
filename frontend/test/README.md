# Flutter 客户端测试框架

## 概述

本测试框架为 Flutter 客户端提供了完整的自动化测试支持，包括单元测试、Widget 测试和集成测试。

## 测试结构

```
test/
├── unit/                    # 单元测试
│   ├── services/           # Service 层测试
│   ├── providers/          # Provider 层测试
│   └── utils/              # 工具类测试
├── widget/                  # Widget 测试
│   ├── screens/            # 页面测试
│   └── widgets/            # 组件测试
└── integration/            # 集成测试
    ├── auth_flow_test.dart
    ├── meeting_flow_test.dart
    └── meeting_ui_test.dart
```

## 测试辅助工具

测试辅助工具位于 `test_helpers/` 目录：

- `test_utils.dart` - 通用测试工具类
- `mock_factories.dart` - Mock 数据工厂
- `test_setup.dart` - 测试设置

## 运行测试

### 运行所有测试

```bash
cd frontend && flutter test
```

或使用脚本：

```bash
./scripts/run_tests.sh
```

### 运行特定类型的测试

```bash
# 单元测试
flutter test test/unit/

# Widget 测试
flutter test test/widget/

# 集成测试
flutter test test/integration/
```

### 生成覆盖率报告

```bash
flutter test --coverage
```

或使用脚本：

```bash
./scripts/run_tests.sh coverage
```

## 测试依赖

测试依赖已在 `pubspec.yaml` 中配置：

- `flutter_test` - Flutter 测试框架
- `integration_test` - 集成测试支持
- `mockito` - Mock 工具（可选，用于 Mock 服务）

## 注意事项

1. **真实后端连接**：集成测试需要连接真实后端服务，确保后端服务正在运行
2. **权限处理**：WebRTC 相关测试可能需要处理设备权限（麦克风、摄像头）
3. **异步操作**：所有异步操作需要使用 `await` 和 `pumpAndSettle()` 等待完成
4. **状态管理**：测试 Riverpod Provider 时需要使用 `ProviderScope` 包装 Widget
5. **资源清理**：测试完成后需要清理所有资源（WebRTC 连接、WebSocket 连接等）

## 测试覆盖目标

- **单元测试覆盖率**：核心业务逻辑 ≥ 80%
- **Widget 测试覆盖率**：关键 UI 组件 ≥ 60%
- **集成测试**：覆盖主要用户流程（登录、创建会议、加入会议、会议界面）

## 编写测试

### 单元测试示例

```dart
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MyService', () {
    test('应该正确执行操作', () {
      // 测试代码
    });
  });
}
```

### Widget 测试示例

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../test_helpers/test_utils.dart';

void main() {
  testWidgets('应该显示正确的 UI', (WidgetTester tester) async {
    await tester.pumpWidget(
      TestUtils.createTestWidget(MyWidget()),
    );
    
    expect(find.text('Hello'), findsOneWidget);
  });
}
```

### 集成测试示例

```dart
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('完整用户流程', (WidgetTester tester) async {
    // 集成测试代码
  });
}
```

## 故障排除

如果遇到导入错误，请确保：

1. 运行 `flutter pub get` 更新依赖
2. 检查文件路径是否正确
3. 确保 `test_helpers/` 目录在正确的位置


