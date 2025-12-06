# 已知问题和解决方案

## 键盘事件警告

### 问题描述

在 macOS 上运行应用时，可能会看到以下警告：

```
A KeyDownEvent is dispatched, but the state shows that the physical key is already pressed.
```

或者：

```
A KeyUpEvent is dispatched, but the state shows that the physical key is not pressed.
```

### 原因

这是 Flutter 框架在 macOS 上的已知问题，通常发生在：
- 处理键盘快捷键时
- 系统键盘事件和 Flutter 事件模型之间的差异
- 某些组合键（如 Control、Command 等）的处理

### 影响

- **不影响功能**: 这只是一个警告，不会影响应用的正常使用
- **可以忽略**: 应用的所有功能都会正常工作
- **控制台噪音**: 可能会在控制台产生一些警告信息

### 解决方案

#### 方案 1: 已自动处理（推荐）

代码中已经添加了错误处理来抑制这个警告。如果仍然看到警告，可以：

1. **忽略它** - 不影响功能
2. **更新 Flutter** - 新版本的 Flutter 可能会修复这个问题
   ```bash
   flutter upgrade
   ```

#### 方案 2: 手动抑制（如果需要）

如果警告仍然出现，可以在 `main.dart` 中调整错误处理：

```dart
FlutterError.onError = (FlutterErrorDetails details) {
  // 忽略键盘事件警告
  final exceptionStr = details.exception.toString();
  if (exceptionStr.contains('KeyDownEvent') ||
      exceptionStr.contains('KeyUpEvent') ||
      exceptionStr.contains('physical key is already pressed') ||
      exceptionStr.contains('physical key is not pressed')) {
    return;
  }
  FlutterError.presentError(details);
};
```

### 相关链接

- [Flutter GitHub Issue](https://github.com/flutter/flutter/issues)
- [Flutter 键盘事件文档](https://api.flutter.dev/flutter/services/HardwareKeyboard-class.html)

## 其他已知问题

### macOS 权限问题

**问题**: 首次运行时可能无法获取摄像头/麦克风

**解决方案**: 
1. 在系统设置中手动授予权限
2. 重启应用
3. 参考 `TROUBLESHOOTING.md`

### WebRTC 连接问题

**问题**: 在某些网络环境下 WebRTC 连接可能失败

**解决方案**:
1. 检查防火墙设置
2. 配置 TURN 服务器
3. 检查网络连接

## 报告问题

如果遇到其他问题，请：

1. 查看日志（应用日志和后端日志）
2. 检查配置文件
3. 查看 `TROUBLESHOOTING.md`
4. 如果问题持续，请提供：
   - 错误信息
   - 复现步骤
   - 系统信息
   - Flutter 版本

