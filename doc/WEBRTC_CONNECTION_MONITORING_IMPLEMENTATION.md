# WebRTC 连接状态监控和自动重连实现

## 概述

本次实现为 WebRTC 服务添加了连接状态监控和自动重连功能，解决了连接断开后用户无法感知和需要手动重连的问题。

## 实现内容

### 1. WebRTC 连接状态监控

#### 1.1 连接状态监听

在 `WebRTCService` 中添加了以下连接状态监听：

- **PeerConnection 连接状态**（`onConnectionState`）
  - `Connected`: 连接已建立
  - `Disconnected`: 连接已断开
  - `Failed`: 连接失败
  - `Closed`: 连接已关闭

- **ICE 连接状态**（`onIceConnectionState`）
  - `Connected`: ICE 连接已建立
  - `Completed`: ICE 连接已完成
  - `Disconnected`: ICE 连接已断开
  - `Failed`: ICE 连接失败

#### 1.2 连接状态流

提供了两个 Stream 供外部监听：

```dart
Stream<RTCPeerConnectionState> get connectionStateStream;
Stream<RTCIceConnectionState> get iceConnectionStateStream;
```

### 2. 自动重连机制

#### 2.1 重连策略

- **指数退避**：重连延迟 = 基础延迟（3秒）× 重连次数
- **最大重连次数**：5次
- **智能重连**：只有在 WebSocket 已连接时才尝试重连 WebRTC

#### 2.2 重连流程

1. 检测到连接断开或失败
2. 检查是否需要自动重连（`_shouldAutoReconnect`）
3. 检查是否正在重连（避免重复重连）
4. 检查 WebSocket 是否已连接（重连需要信令服务器）
5. 如果未达到最大重连次数，安排重连
6. 重连时：
   - 强制重新初始化 PeerConnection
   - 重新获取媒体流
   - 重新创建并发送 offer

#### 2.3 重连状态管理

- `_isReconnecting`: 标记是否正在重连
- `_reconnectAttempts`: 记录重连次数
- `_shouldAutoReconnect`: 控制是否启用自动重连

### 3. 集成到会议状态管理

#### 3.1 连接状态监听设置

在 `MeetingNotifier` 中添加了 `setupConnectionMonitoring()` 方法：

- 监听 WebRTC 连接状态变化
- 监听 WebRTC ICE 连接状态变化
- 监听 WebSocket 连接状态变化
- 在 WebSocket 重连成功后，自动触发 WebRTC 重连

#### 3.2 自动触发重连

当 WebSocket 重连成功后，系统会：

1. 检查 WebRTC 连接状态
2. 如果 WebRTC 未连接或连接失败，自动触发重连
3. 如果 ICE 连接失败，也会触发重连

## 代码变更

### 1. `frontend/lib/services/webrtc_service.dart`

**新增功能：**
- 连接状态监听（`onConnectionState`, `onIceConnectionState`）
- 连接状态流（`connectionStateStream`, `iceConnectionStateStream`）
- 自动重连机制（`_scheduleReconnect`, `_reconnect`）
- 重连状态管理（`_isReconnecting`, `_reconnectAttempts`）
- 手动重连方法（`reconnect()`）
- 启用/禁用自动重连（`setAutoReconnect()`）

**新增方法：**
- `_handleConnectionStateChange()`: 处理连接状态变化
- `_handleIceConnectionStateChange()`: 处理 ICE 连接状态变化
- `_scheduleReconnect()`: 安排自动重连
- `_reconnect()`: 执行重连
- `_cancelReconnectTimer()`: 取消重连定时器
- `reconnect()`: 手动触发重连（公开方法）
- `setAutoReconnect()`: 启用/禁用自动重连

**新增属性：**
- `connectionState`: 获取当前连接状态
- `iceConnectionState`: 获取当前 ICE 连接状态
- `isReconnecting`: 是否正在重连

### 2. `frontend/lib/providers/meeting/meeting_notifier.dart`

**新增功能：**
- 连接状态监听设置（`setupConnectionMonitoring()`）
- WebSocket 重连后自动触发 WebRTC 重连
- 连接状态订阅管理

**新增订阅：**
- `_webrtcConnectionStateSubscription`: WebRTC 连接状态订阅
- `_webrtcIceConnectionStateSubscription`: WebRTC ICE 连接状态订阅
- `_websocketConnectionStateSubscription`: WebSocket 连接状态订阅

**新增方法：**
- `setupConnectionMonitoring()`: 设置连接状态监听
- `_reconnectWebRTC()`: 手动触发 WebRTC 重连

## 使用方式

### 1. 自动重连（默认启用）

连接状态监控和自动重连会在加入会议时自动设置：

```dart
// 在 createAndJoinMeeting 或 joinMeeting 中
await _signalingService.connect(meeting.meetingId);
setupConnectionMonitoring(); // 设置连接状态监听
await _webrtcService.initialize();
await _webrtcService.createOffer();
```

### 2. 手动重连

如果需要手动触发重连：

```dart
await _webrtcService.reconnect();
```

### 3. 禁用自动重连

如果需要禁用自动重连：

```dart
_webrtcService.setAutoReconnect(false);
```

### 4. 监听连接状态

如果需要监听连接状态变化：

```dart
_webrtcService.connectionStateStream.listen((state) {
  print('连接状态: $state');
});

_webrtcService.iceConnectionStateStream.listen((state) {
  print('ICE 连接状态: $state');
});
```

## 日志输出

实现中添加了详细的日志输出，便于调试和监控：

- `📡 [连接监控]`: 连接状态变化
- `✅ [连接监控]`: 连接成功
- `⚠️ [连接监控]`: 连接警告
- `❌ [连接监控]`: 连接错误
- `🔄 [连接监控]`: 重连操作
- `🧊 [连接监控]`: ICE 连接状态

## 测试建议

### 1. 连接断开测试

- 断开网络连接，观察是否自动重连
- 恢复网络连接，观察是否成功重连

### 2. WebSocket 重连测试

- 断开 WebSocket 连接
- 观察 WebSocket 重连后是否自动触发 WebRTC 重连

### 3. 重连次数限制测试

- 模拟连续失败场景，观察是否在达到最大重连次数后停止重连

### 4. 并发重连测试

- 确保不会同时触发多个重连操作

## 注意事项

1. **重连需要 WebSocket 连接**：只有在 WebSocket 已连接时才会尝试重连 WebRTC
2. **重连会重新初始化连接**：重连时会强制重新初始化 PeerConnection，可能会短暂中断媒体流
3. **重连次数限制**：达到最大重连次数（5次）后，需要手动触发重连
4. **资源清理**：在 `dispose()` 时会自动停止重连和清理资源

## 后续优化建议

1. **用户提示**：在连接断开和重连时，可以向用户显示提示信息
2. **重连策略优化**：可以根据网络质量调整重连延迟
3. **连接质量监控**：结合质量监控，在连接质量差时主动重连
4. **重连统计**：记录重连次数和成功率，用于分析和优化





