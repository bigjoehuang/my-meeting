# WebSocket 信令服务文档

## 概述

WebSocket 信令服务用于处理 WebRTC 连接建立过程中的信令传输，包括 offer/answer 交换、ICE candidate 交换等。

## 架构设计

### 代码重用原则

1. **统一的配置管理**：所有配置通过 `config.GetConfig()` 获取
2. **共享的 JWT 验证**：复用 `middleware.GetClaimsFromToken()` 进行认证
3. **Hub 模式**：使用 Hub 管理所有 WebSocket 连接，避免重复代码

### 组件说明

#### 1. Hub (`internal/signaling/hub.go`)
- 管理所有 WebSocket 连接
- 按会议 ID 组织客户端
- 处理消息广播和转发
- 线程安全的消息传递

#### 2. Client (`internal/signaling/client.go`)
- 代表单个 WebSocket 连接
- 处理消息的读取和写入
- 管理连接生命周期（ping/pong）

#### 3. Handler (`internal/signaling/handler.go`)
- HTTP 升级为 WebSocket
- JWT 认证
- 客户端注册

## 连接方式

### WebSocket 连接地址

```
ws://localhost:8080/signaling/ws?token=<JWT_TOKEN>&meeting_id=<MEETING_ID>
```

或使用 Authorization header：

```
Authorization: Bearer <JWT_TOKEN>
```

### 连接参数

- `token` (必需): JWT 认证令牌
- `meeting_id` (必需): 会议 ID

## 消息格式

### 标准消息格式

```json
{
  "type": "string",      // 消息类型
  "from": "string",      // 发送者用户ID
  "to": "string",        // 接收者用户ID（可选，不填则广播）
  "meeting_id": "string", // 会议ID（自动填充）
  "data": {}             // 消息数据
}
```

## 支持的消息类型

### 1. WebRTC 信令消息

#### offer - WebRTC 连接提议
```json
{
  "type": "offer",
  "from": "user123",
  "data": {
    "sdp": "v=0\r\no=- 123456 2 IN IP4 127.0.0.1..."
  }
}
```

#### answer - WebRTC 连接应答
```json
{
  "type": "answer",
  "from": "user456",
  "to": "user123",
  "data": {
    "sdp": "v=0\r\no=- 789012 2 IN IP4 127.0.0.1..."
  }
}
```

#### candidate - ICE 候选信息
```json
{
  "type": "candidate",
  "from": "user123",
  "to": "user456",
  "data": {
    "candidate": "candidate:1 1 UDP 2130706431 192.168.1.100 8998 typ host"
  }
}
```

### 2. 状态消息

#### mute - 音频静音状态
```json
{
  "type": "mute",
  "from": "user123",
  "data": {
    "is_muted": true
  }
}
```

#### video - 视频开关状态
```json
{
  "type": "video",
  "from": "user123",
  "data": {
    "is_video_on": false
  }
}
```

#### screen_share - 屏幕共享状态
```json
{
  "type": "screen_share",
  "from": "user123",
  "data": {
    "is_sharing": true
  }
}
```

### 3. 系统消息

#### join - 用户加入通知（服务器自动发送）
```json
{
  "type": "join",
  "from": "server",
  "data": {
    "user_id": "user789",
    "username": "alice",
    "nickname": "Alice"
  }
}
```

#### leave - 用户离开通知（服务器自动发送）
```json
{
  "type": "leave",
  "from": "server",
  "data": {
    "user_id": "user789"
  }
}
```

### 4. 聊天消息

#### chat - 实时聊天消息
```json
{
  "type": "chat",
  "from": "user123",
  "data": {
    "message": "Hello everyone!"
  }
}
```

## 使用示例

### JavaScript/TypeScript 客户端

```javascript
// 1. 获取 JWT token（通过登录接口）
const token = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...";
const meetingId = "550e8400-e29b-41d4-a716-446655440000";

// 2. 建立 WebSocket 连接
const ws = new WebSocket(
  `ws://localhost:8080/signaling/ws?token=${token}&meeting_id=${meetingId}`
);

// 3. 处理连接事件
ws.onopen = () => {
  console.log("WebSocket connected");
};

// 4. 接收消息
ws.onmessage = (event) => {
  const message = JSON.parse(event.data);
  
  switch (message.type) {
    case "join":
      console.log("User joined:", message.data);
      break;
    case "offer":
      // 处理 WebRTC offer
      handleOffer(message.data.sdp);
      break;
    case "answer":
      // 处理 WebRTC answer
      handleAnswer(message.data.sdp);
      break;
    case "candidate":
      // 处理 ICE candidate
      handleCandidate(message.data.candidate);
      break;
  }
};

// 5. 发送消息
function sendOffer(sdp) {
  ws.send(JSON.stringify({
    type: "offer",
    data: { sdp: sdp }
  }));
}

function sendAnswer(sdp, targetUserId) {
  ws.send(JSON.stringify({
    type: "answer",
    to: targetUserId,
    data: { sdp: sdp }
  }));
}

function sendCandidate(candidate, targetUserId) {
  ws.send(JSON.stringify({
    type: "candidate",
    to: targetUserId,
    data: { candidate: candidate }
  }));
}
```

## 消息路由规则

1. **广播消息**：如果 `to` 字段为空，消息会广播给同一会议中的所有其他客户端
2. **定向消息**：如果 `to` 字段有值，消息只发送给指定的客户端
3. **自动过滤**：消息不会发送回发送者本身

## 连接管理

### 自动重连

客户端应该实现自动重连机制：

```javascript
let ws;
let reconnectAttempts = 0;
const maxReconnectAttempts = 5;

function connect() {
  ws = new WebSocket(`ws://localhost:8080/signaling/ws?token=${token}&meeting_id=${meetingId}`);
  
  ws.onclose = () => {
    if (reconnectAttempts < maxReconnectAttempts) {
      reconnectAttempts++;
      setTimeout(connect, 1000 * reconnectAttempts);
    }
  };
  
  ws.onopen = () => {
    reconnectAttempts = 0; // Reset on successful connection
  };
}
```

### 心跳机制

服务器会自动发送 ping 消息，客户端需要响应 pong。如果 60 秒内没有收到 pong，连接会被关闭。

## 错误处理

### 认证失败

如果 token 无效，连接会被拒绝，返回 HTTP 401。

### 缺少参数

如果缺少 `meeting_id`，返回 HTTP 400。

### 连接错误

如果连接过程中出现错误，WebSocket 会关闭，客户端应该实现重连逻辑。

## 性能考虑

1. **消息大小限制**：单条消息最大 512KB
2. **连接超时**：60 秒无活动自动断开
3. **并发连接**：每个会议支持多个并发连接
4. **消息缓冲**：每个客户端有 256 条消息的缓冲队列

## 安全考虑

1. **JWT 认证**：所有连接必须提供有效的 JWT token
2. **Origin 检查**：生产环境应该启用严格的 Origin 检查
3. **HTTPS/WSS**：生产环境必须使用 WSS（WebSocket Secure）

## 测试

可以使用 `wscat` 工具测试 WebSocket 连接：

```bash
# 安装 wscat
npm install -g wscat

# 连接测试
wscat -c "ws://localhost:8080/signaling/ws?token=YOUR_TOKEN&meeting_id=YOUR_MEETING_ID"
```

## 集成说明

WebSocket 信令服务已集成到主路由中：

- **路由**：`GET /signaling/ws`
- **认证**：通过 JWT token（query 参数或 Authorization header）
- **启动**：Hub 在服务器启动时自动运行

## 代码重用

### 配置管理
- 使用 `config.GetConfig()` 获取统一配置
- JWT 配置通过 `config.LoadJWTConfig()` 获取

### 认证
- 复用 `middleware.GetClaimsFromToken()` 进行 JWT 验证
- 与 RESTful API 使用相同的认证机制

### 消息处理
- Hub 模式统一管理所有连接
- 避免重复的连接管理代码

