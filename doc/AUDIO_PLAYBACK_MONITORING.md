# 音频播放质量监控功能文档

## 概述

音频播放质量监控功能用于监控远程音频流的播放状态、音量和播放失败重试。该功能可以帮助检测和解决音频播放问题，提升用户体验。

## 功能特性

### 1. 播放状态监控

监控音频播放的实时状态，包括：
- **未初始化**：监控器尚未启动
- **正在初始化**：监控器正在启动
- **播放中**：音频正常播放
- **播放失败**：检测到播放失败
- **已停止**：监控已停止

### 2. 音频音量监控

实时监控音频音量（0.0 - 1.0），通过以下方式获取：
- 优先使用 WebRTC 的 `getStats` API 获取真实的音频级别
- 如果无法获取统计信息，使用降级方案（基于轨道状态估算）

### 3. 播放失败重试机制

当检测到播放失败时，自动触发重试机制：
- 连续失败 3 次后认为播放失败
- 自动重试最多 3 次
- 每次重试间隔 5 秒
- 重试时自动重新启用音频轨道

## 使用方法

### 基本使用

音频播放监控会在收到远程音频流时自动启动，无需手动配置。

```dart
// WebRTCService 会自动为每个远程音频流创建监控器
final webrtcService = WebRTCService(signalingService);

// 监听播放状态变化
webrtcService.playbackStatusStream.listen((statusMap) {
  statusMap.forEach((userId, status) {
    print('用户 $userId 的播放状态: $status');
  });
});

// 监听音频音量变化
webrtcService.audioVolumeStream.listen((volumeMap) {
  volumeMap.forEach((userId, volume) {
    print('用户 $userId 的音量: ${volume.toStringAsFixed(4)}');
  });
});
```

### 获取特定用户的播放状态

```dart
// 获取指定用户的播放状态
final status = webrtcService.getPlaybackStatus(userId);
if (status == AudioPlaybackStatus.playing) {
  print('用户 $userId 的音频正在播放');
} else if (status == AudioPlaybackStatus.failed) {
  print('用户 $userId 的音频播放失败');
}

// 获取指定用户的音频音量
final volume = webrtcService.getAudioVolume(userId);
print('用户 $userId 的音量: ${volume.toStringAsFixed(4)}');
```

## 配置参数

监控器的配置参数可以在 `AudioPlaybackMonitor` 类中调整：

```dart
// 监控间隔（默认 2 秒）
static const Duration _monitorInterval = Duration(seconds: 2);

// 重试延迟（默认 5 秒）
static const Duration _retryDelay = Duration(seconds: 5);

// 最大重试次数（默认 3 次）
static const int _maxRetries = 3;

// 播放失败阈值（连续多少次检测失败才认为播放失败，默认 3 次）
static const int _failureThreshold = 3;
```

## 日志输出

监控器会输出详细的日志信息，包括：
- 监控启动/停止
- 播放状态变化
- 音量更新
- 播放失败和重试

日志标签：`音频播放监控`

示例日志：
```
✅ [音频播放监控] 已启动监控 - 用户ID: 123, 流ID: stream-abc
✅ [音频播放监控] 音频正在播放 - 用户ID: 123, 音量: 0.5234
🔊 [音频播放监控] 音量更新 - 用户ID: 123, 音量: 0.6123
⚠️ [音频播放监控] 播放检测失败 - 用户ID: 123, 连续失败次数: 1/3
❌ [音频播放监控] 播放失败 - 用户ID: 123, 连续失败次数: 3
🔄 [音频播放监控] 开始重试播放 - 用户ID: 123
✅ [音频播放监控] 重试成功，播放已恢复 - 用户ID: 123
```

## 实现细节

### 播放状态检测

监控器通过以下方式检测播放状态：
1. 检查流中是否有音频轨道
2. 检查音频轨道是否启用且未静音
3. 尝试获取音频音量（验证音频数据是否正在传输）

### 音量检测

音量检测使用 WebRTC 的 `getStats` API：
1. 优先获取 `audioLevel`（标准化值，0-1 之间）
2. 如果不可用，尝试获取 `totalAudioEnergy` 并归一化
3. 如果都无法获取，使用降级方案（基于轨道状态估算）

### 重试机制

重试机制的工作流程：
1. 检测到播放失败（连续失败达到阈值）
2. 等待重试延迟（5 秒）
3. 调用失败回调（如果设置）
4. 尝试恢复播放（重新启用音频轨道）
5. 如果恢复成功，重置失败计数
6. 如果恢复失败，继续重试（最多 3 次）

## 注意事项

1. **性能影响**：监控器每 2 秒执行一次检查，对性能影响较小
2. **统计信息可用性**：某些平台可能不支持 WebRTC 统计 API，会使用降级方案
3. **重试限制**：达到最大重试次数后，监控器会停止重试，但会继续监控
4. **资源清理**：监控器会在流被移除或 WebRTCService 被 dispose 时自动清理

## 故障排查

### 问题：监控器未启动

**可能原因**：
- 流中没有音频轨道
- 用户ID 未正确映射

**解决方法**：
- 检查日志中的警告信息
- 确认流中确实包含音频轨道
- 检查 `_streamToUserIdMap` 是否正确设置

### 问题：音量始终为 0

**可能原因**：
- WebRTC 统计 API 不可用
- 音频轨道未启用或静音
- 没有音频数据正在传输

**解决方法**：
- 检查日志中的警告信息
- 确认音频轨道状态（enabled, muted）
- 检查网络连接和音频传输

### 问题：播放失败但重试无效

**可能原因**：
- 网络连接问题
- 音频轨道已被移除
- 达到最大重试次数

**解决方法**：
- 检查网络连接状态
- 检查日志中的错误信息
- 考虑手动重新初始化连接

## 未来改进

1. **更精确的音量检测**：使用音频分析 API 获取更准确的音量值
2. **自适应监控间隔**：根据播放状态动态调整监控间隔
3. **更多重试策略**：支持指数退避等重试策略
4. **播放质量指标**：添加延迟、丢包率等质量指标
5. **用户通知**：播放失败时通知用户





