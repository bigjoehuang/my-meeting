# WebRTC SFU 服务器实现文档

## 概述

本文档描述了 WebRTC SFU (Selective Forwarding Unit) 服务器的实现。SFU 服务器用于在多个客户端之间转发媒体流，实现多人视频会议功能。

## 架构设计

### 核心组件

1. **SFU** (`internal/sfu/sfu.go`)
   - 管理所有房间（Room）
   - 创建和删除房间
   - 管理 Peer 连接

2. **Room** (`internal/sfu/room.go`)
   - 管理一个会议中的所有 Peer 连接
   - 处理媒体流转发
   - 配置 ICE 服务器（STUN/TURN）

3. **Peer** (`internal/sfu/peer.go`)
   - 表示一个 WebRTC 对等连接
   - 处理 offer/answer 交换
   - 处理 ICE candidate 交换
   - 管理媒体轨道

### 工作流程

1. **客户端连接**
   - 客户端通过 WebSocket 连接到信令服务器
   - 信令服务器验证 JWT token
   - 创建 Client 实例并注册到 Hub

2. **WebRTC 信令交换**
   - 客户端发送 `offer` 消息
   - SFU 创建 Peer 连接
   - SFU 设置远程描述（offer）
   - SFU 创建 `answer` 并返回给客户端
   - 交换 ICE candidates

3. **媒体流转发**
   - 当客户端发送媒体流时，SFU 接收轨道
   - SFU 将轨道转发给房间中的其他所有客户端
   - 每个客户端接收其他所有客户端的媒体流

## 文件结构

```
backend/internal/sfu/
├── sfu.go      # SFU 服务器主文件
├── room.go      # 房间管理
└── peer.go      # Peer 连接管理
```

## 关键功能

### 1. 房间管理

```go
// 获取或创建房间
room := sfu.GetOrCreateRoom(meetingID)

// 创建 Peer
peer, err := sfu.CreatePeer(room, userID)

// 移除 Peer
sfu.RemovePeer(meetingID, peerID)
```

### 2. WebRTC 信令处理

在 `internal/signaling/client.go` 中处理：

- **offer**: 客户端发送 offer，SFU 创建 answer
- **answer**: 客户端发送 answer（用于 P2P 模式，SFU 模式中由服务器生成）
- **candidate**: 交换 ICE candidates

### 3. 媒体流转发

当 Peer 接收到媒体轨道时：

1. 创建本地轨道用于转发
2. 将轨道添加到其他所有 Peer 连接
3. 在 goroutine 中转发 RTP 数据包

## 配置

SFU 使用配置文件中的 WebRTC 设置：

```yaml
webrtc:
  stun_servers:
    - stun:stun.l.google.com:19302
  turn_servers: []
```

## 测试

使用 `backend/scripts/test_sfu.py` 测试 SFU 功能：

```bash
cd backend
python scripts/test_sfu.py
```

测试包括：
1. 基本 SFU 功能测试（单个客户端）
2. 多客户端连接测试

## 使用示例

### 客户端连接流程

1. 用户登录获取 JWT token
2. 创建或加入会议
3. 连接到 WebSocket：
   ```
   ws://localhost:8080/signaling/ws?token=<JWT>&meeting_id=<meeting_id>
   ```
4. 发送 WebRTC offer：
   ```json
   {
     "type": "offer",
     "data": {
       "sdp": "<SDP string>",
       "type": "offer"
     }
   }
   ```
5. 接收 answer：
   ```json
   {
     "type": "answer",
     "from": "server",
     "data": {
       "sdp": "<SDP string>",
       "type": "answer"
     }
   }
   ```
6. 交换 ICE candidates

## 注意事项

1. **资源管理**: 确保在客户端断开连接时正确清理 Peer 连接
2. **性能优化**: 对于大量客户端，考虑使用更高效的媒体流转发机制
3. **错误处理**: 处理网络错误、连接失败等情况
4. **安全性**: 确保所有连接都经过 JWT 认证

## 未来改进

1. **TURN 服务器支持**: 添加 TURN 服务器配置以支持 NAT 穿透
2. **媒体流录制**: 实现会议录制功能
3. **屏幕共享**: 支持屏幕共享功能
4. **音频/视频控制**: 实现静音、关闭视频等功能
5. **性能监控**: 添加连接质量监控和统计

