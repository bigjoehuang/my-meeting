# 前端日志工具使用指南

## 概述

项目已统一使用 `AppLogger` 工具类进行日志输出，所有日志都会自动添加时间戳。

## 日志格式

所有日志的格式为：
```
[HH:mm:ss.SSS] [标签] 日志内容
```

例如：
```
[22:44:23.936] [音频传输] 开始获取本地媒体流 - 平台: TargetPlatform.macOS
```

## 使用方法

### 1. 导入日志工具

```dart
import '../utils/app_logger.dart';
```

### 2. 使用日志方法

#### 基础日志方法

```dart
// 调试日志
AppLogger.debug('这是一条调试信息', tag: '模块名');

// 信息日志
AppLogger.info('这是一条信息', tag: '模块名');

// 警告日志
AppLogger.warning('这是一条警告', tag: '模块名');

// 错误日志（支持错误对象和堆栈跟踪）
AppLogger.error('这是一条错误', tag: '模块名', error: exception, stackTrace: stackTrace);

// 成功日志
AppLogger.success('操作成功', tag: '模块名');
```

#### 专用日志方法

```dart
// 请求日志
AppLogger.request('发送请求: POST /api/users', tag: 'API');

// 响应日志
AppLogger.response('收到响应: 200 OK', tag: 'API');

// 用户操作日志
AppLogger.userAction('用户登录', tag: '认证');

// 音频相关日志
AppLogger.audio('音频流已准备就绪', tag: '音频传输');

// 视频相关日志
AppLogger.video('视频流已准备就绪', tag: '视频传输');

// WebRTC 相关日志
AppLogger.webrtc('WebRTC 连接建立完成', tag: 'WebRTC');

// 网络相关日志
AppLogger.network('网络连接已建立', tag: '网络');

// 数据库相关日志
AppLogger.database('数据已保存', tag: '数据库');
```

#### 分隔线

```dart
// 输出分隔线（用于区分不同的日志块）
AppLogger.separator(label: '错误详情');
```

## 替换现有的 debugPrint

### 替换规则

1. **简单日志** → `AppLogger.debug()`
   ```dart
   // 替换前
   debugPrint('这是一条日志');
   
   // 替换后
   AppLogger.debug('这是一条日志');
   ```

2. **带 emoji 的日志** → 使用对应的专用方法
   ```dart
   // 替换前
   debugPrint('✅ 操作成功');
   debugPrint('❌ 操作失败');
   debugPrint('⚠️ 警告信息');
   debugPrint('📤 发送请求');
   debugPrint('📥 收到响应');
   debugPrint('🚀 用户操作');
   debugPrint('🎤 音频相关');
   debugPrint('📡 WebRTC 相关');
   
   // 替换后
   AppLogger.success('操作成功');
   AppLogger.error('操作失败');
   AppLogger.warning('警告信息');
   AppLogger.request('发送请求');
   AppLogger.response('收到响应');
   AppLogger.userAction('用户操作');
   AppLogger.audio('音频相关');
   AppLogger.webrtc('WebRTC 相关');
   ```

3. **带标签的日志** → 使用 `tag` 参数
   ```dart
   // 替换前
   debugPrint('📤 [音频传输] 开始获取本地媒体流');
   
   // 替换后
   AppLogger.audio('开始获取本地媒体流', tag: '音频传输');
   ```

4. **错误日志** → 使用 `error` 和 `stackTrace` 参数
   ```dart
   // 替换前
   debugPrint('❌ 错误: $e');
   debugPrint('堆栈: $stackTrace');
   
   // 替换后
   AppLogger.error('操作失败', error: e, stackTrace: stackTrace);
   ```

### 批量替换示例

#### 示例 1: 音频传输日志

```dart
// 替换前
debugPrint('📤 [音频传输] 开始获取本地媒体流');
debugPrint('✅ [音频传输] 成功获取本地媒体流');
debugPrint('❌ [音频传输] 获取失败: $e');

// 替换后
AppLogger.audio('开始获取本地媒体流', tag: '音频传输');
AppLogger.success('成功获取本地媒体流', tag: '音频传输');
AppLogger.error('获取失败', tag: '音频传输', error: e);
```

#### 示例 2: WebRTC 日志

```dart
// 替换前
debugPrint('📡 [WebRTC] 连接建立完成');
debugPrint('❌ [WebRTC] 连接失败: $e');
debugPrint('⚠️ [WebRTC] 警告信息');

// 替换后
AppLogger.webrtc('连接建立完成', tag: 'WebRTC');
AppLogger.error('连接失败', tag: 'WebRTC', error: e);
AppLogger.warning('警告信息', tag: 'WebRTC');
```

#### 示例 3: API 请求日志

```dart
// 替换前
debugPrint('📤 [Dio] 请求: POST /api/users');
debugPrint('📥 [Dio] 响应: 200 OK');
debugPrint('❌ [Dio] 错误: $e');

// 替换后
AppLogger.request('请求: POST /api/users', tag: 'Dio');
AppLogger.response('响应: 200 OK', tag: 'Dio');
AppLogger.error('请求失败', tag: 'Dio', error: e);
```

## 已更新的文件

以下文件已经更新为使用 `AppLogger`：

- ✅ `lib/services/webrtc_service.dart` - 所有日志已更新

## 待更新的文件

以下文件仍在使用 `debugPrint`，可以逐步更新：

- `lib/providers/meeting/meeting_notifier.dart`
- `lib/services/signaling_service.dart`
- `lib/services/api_service.dart`
- `lib/services/api/dio_client.dart`
- `lib/utils/error_handler.dart`
- `lib/providers/auth/auth_notifier.dart`
- 其他文件...

## 注意事项

1. **时间戳格式**: 所有日志自动添加时间戳 `[HH:mm:ss.SSS]`
2. **标签使用**: 建议为每个模块使用有意义的标签，便于日志过滤和查找
3. **错误处理**: 错误日志会自动包含错误对象和堆栈跟踪（如果提供）
4. **性能**: `AppLogger` 内部使用 `debugPrint`，在 release 模式下不会输出日志

## 日志查看

运行应用时，所有日志都会输出到控制台，格式如下：

```
[22:44:23.936] [音频传输] 开始获取本地媒体流 - 平台: TargetPlatform.macOS
[22:44:23.937] [音频传输] 成功获取本地媒体流 - 流ID: CFB09CDB-CFDD-4FB7-A179-1AD860A5DCE2
[22:44:24.123] [WebRTC] 收到 answer - SDP 长度: 1234, 类型: answer
[22:44:24.456] [WebRTC] WebRTC 连接建立完成
```

## 迁移计划

建议按以下顺序逐步迁移：

1. ✅ WebRTC 服务（已完成）
2. 信令服务
3. API 服务
4. 状态管理（Provider）
5. 其他服务

每次迁移一个模块，确保功能正常后再继续。







