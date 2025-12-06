# 屏幕共享功能实现总结

## 概述

已实现完整的屏幕共享功能，支持参与者在会议中共享屏幕。屏幕共享流通过WebRTC传输，由SFU服务器转发给其他参与者。

## 已完成的功能

### 1. 客户端状态跟踪 ✅

在 `internal/signaling/client.go` 中：
- 添加了 `IsSharingScreen` 字段来跟踪屏幕共享状态
- 在加入会议时，屏幕共享状态会包含在join消息中

### 2. 信令消息处理 ✅

在 `internal/signaling/client.go` 中添加了屏幕共享消息处理：
- `screen_share_start`: 开始屏幕共享
- `screen_share_stop`: 停止屏幕共享
- `screen_share`: 通用屏幕共享消息（向后兼容）

### 3. 状态广播 ✅

- 屏幕共享状态变化会自动广播给会议中的所有参与者
- 新加入的参与者会收到当前所有参与者的屏幕共享状态
- 离开会议时会自动停止屏幕共享状态

### 4. SFU 支持 ✅

在 `internal/sfu/room.go` 中：
- 增强了 `ForwardTrack` 方法，能够识别和转发屏幕共享流
- 屏幕共享流通过stream ID识别（包含"screen"关键字）
- 屏幕共享流像普通视频流一样被转发给所有参与者

## 技术实现

### 1. 屏幕共享流识别

SFU通过以下方式识别屏幕共享流：
- 检查stream ID是否包含"screen"关键字
- 屏幕共享流通常是视频轨道（`webrtc.RTPCodecTypeVideo`）

### 2. 消息格式

#### 开始屏幕共享
```json
{
  "type": "screen_share_start",
  "from": "user_id",
  "meeting_id": "meeting_uuid",
  "data": {
    "sharing": true
  }
}
```

#### 停止屏幕共享
```json
{
  "type": "screen_share_stop",
  "from": "user_id",
  "meeting_id": "meeting_uuid",
  "data": {
    "sharing": false
  }
}
```

#### 加入会议（包含屏幕共享状态）
```json
{
  "type": "join",
  "from": "server",
  "meeting_id": "meeting_uuid",
  "data": {
    "user_id": "123",
    "username": "user1",
    "nickname": "User 1",
    "is_muted": false,
    "is_video_on": true,
    "is_sharing_screen": false
  }
}
```

## 前端集成指南

### 1. 开始屏幕共享

前端需要：
1. 使用 `getDisplayMedia()` API获取屏幕流
2. 将屏幕流添加到WebRTC PeerConnection
3. 发送 `screen_share_start` 消息到服务器

示例代码（JavaScript）：
```javascript
// 开始屏幕共享
async function startScreenShare(peerConnection) {
  try {
    // 获取屏幕流
    const screenStream = await navigator.mediaDevices.getDisplayMedia({
      video: true,
      audio: true // 可选：同时共享系统音频
    });
    
    // 将屏幕流添加到PeerConnection
    screenStream.getTracks().forEach(track => {
      peerConnection.addTrack(track, screenStream);
    });
    
    // 发送开始屏幕共享消息
    const message = {
      type: "screen_share_start",
      from: userId,
      meeting_id: meetingId,
      data: {
        sharing: true
      }
    };
    websocket.send(JSON.stringify(message));
    
    // 监听屏幕共享停止事件
    screenStream.getVideoTracks()[0].addEventListener('ended', () => {
      stopScreenShare(peerConnection);
    });
    
  } catch (error) {
    console.error("Error starting screen share:", error);
  }
}
```

### 2. 停止屏幕共享

```javascript
// 停止屏幕共享
function stopScreenShare(peerConnection) {
  // 停止所有屏幕共享轨道
  peerConnection.getSenders().forEach(sender => {
    if (sender.track && sender.track.kind === 'video') {
      // 检查是否是屏幕共享轨道（通过stream ID）
      if (sender.track.streamId && sender.track.streamId.includes('screen')) {
        sender.track.stop();
        peerConnection.removeTrack(sender);
      }
    }
  });
  
  // 发送停止屏幕共享消息
  const message = {
    type: "screen_share_stop",
    from: userId,
    meeting_id: meetingId,
    data: {
      sharing: false
    }
  };
  websocket.send(JSON.stringify(message));
}
```

### 3. 接收屏幕共享流

```javascript
// 监听远程屏幕共享流
peerConnection.ontrack = (event) => {
  const [remoteStream] = event.streams;
  
  // 检查是否是屏幕共享流
  if (remoteStream.id && remoteStream.id.includes('screen')) {
    // 显示屏幕共享流
    const screenShareVideo = document.getElementById('screen-share-video');
    screenShareVideo.srcObject = remoteStream;
    
    // 通知UI更新
    onScreenShareStarted(event.track.id, remoteStream);
  } else {
    // 普通视频流
    const videoElement = document.getElementById('user-video');
    videoElement.srcObject = remoteStream;
  }
};
```

### 4. 处理屏幕共享状态消息

```javascript
// 处理WebSocket消息
websocket.onmessage = (event) => {
  const message = JSON.parse(event.data);
  
  switch (message.type) {
    case 'screen_share_start':
      // 其他用户开始屏幕共享
      onRemoteScreenShareStarted(message.from, message.data);
      break;
      
    case 'screen_share_stop':
      // 其他用户停止屏幕共享
      onRemoteScreenShareStopped(message.from, message.data);
      break;
      
    case 'join':
      // 新用户加入，检查是否正在屏幕共享
      if (message.data.is_sharing_screen) {
        onRemoteScreenShareStarted(message.data.user_id, { sharing: true });
      }
      break;
  }
};
```

## 特性

### 1. 自动状态同步
- 新加入的参与者会自动收到当前所有参与者的屏幕共享状态
- 屏幕共享状态变化会实时广播给所有参与者

### 2. 多用户支持
- 支持多个用户同时进行屏幕共享
- 每个屏幕共享流独立传输和显示

### 3. 自动清理
- 用户离开会议时，屏幕共享状态自动清除
- 屏幕共享流自动断开

### 4. 与现有功能兼容
- 屏幕共享不影响音频/视频通话
- 可以与录制功能配合使用（录制不包含屏幕共享视频）

## 注意事项

1. **浏览器权限**: 屏幕共享需要用户授权，浏览器会弹出权限请求对话框

2. **性能考虑**: 
   - 屏幕共享通常需要更高的带宽
   - 建议使用适当的视频编码参数（分辨率、帧率、码率）

3. **流ID约定**: 
   - 前端应确保屏幕共享流的stream ID包含"screen"关键字
   - 例如：`screen-${userId}-${timestamp}`

4. **多轨道处理**: 
   - 屏幕共享可能包含视频和音频轨道
   - SFU会转发所有轨道

## 后续改进建议

1. **主持人控制**: 允许主持人停止参与者的屏幕共享
2. **屏幕共享权限**: 限制只有特定角色可以屏幕共享
3. **屏幕共享录制**: 可选地将屏幕共享流包含在录制中
4. **屏幕共享质量设置**: 允许用户调整屏幕共享质量
5. **多屏幕支持**: 支持同时共享多个屏幕
6. **应用窗口选择**: 允许用户选择共享特定应用窗口而非整个屏幕

## 相关文件

- `internal/signaling/client.go` - 屏幕共享消息处理
- `internal/signaling/hub.go` - 状态广播
- `internal/sfu/room.go` - 屏幕共享流转发

## 测试建议

1. **功能测试**:
   - 测试开始/停止屏幕共享
   - 测试多用户同时屏幕共享
   - 测试新用户加入时状态同步

2. **性能测试**:
   - 测试高分辨率屏幕共享
   - 测试多用户同时观看屏幕共享
   - 测试网络延迟和带宽使用

3. **兼容性测试**:
   - 测试不同浏览器的屏幕共享功能
   - 测试移动设备（如果支持）





