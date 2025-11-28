# API接口文档

## 1. 概述

本文档详细描述了会议软件系统的API接口规范，包括请求地址、请求方法、请求参数、响应格式等信息。API采用RESTful风格设计，使用JSON格式进行数据交换。

## 2. 公共参数

### 2.1 请求头
```
Content-Type: application/json
Authorization: Bearer {access_token} (部分接口需要)
```

### 2.2 响应格式
```json
{
  "code": 200,
  "message": "success",
  "data": {}
}
```

**响应码说明：**
- `200`: 请求成功
- `400`: 请求参数错误
- `401`: 未授权
- `403`: 禁止访问
- `404`: 资源不存在
- `500`: 服务器内部错误

## 3. 用户认证接口

### 3.1 用户注册

**请求URL:** `POST /api/v1/users/register`

**请求参数:**
```json
{
  "username": "string",
  "email": "string",
  "password": "string",
  "nickname": "string"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "user_id": 123456,
    "username": "john_doe",
    "email": "john@example.com",
    "nickname": "John",
    "created_at": "2023-05-01T10:00:00Z"
  }
}
```

### 3.2 用户登录

**请求URL:** `POST /api/v1/users/login`

**请求参数:**
```json
{
  "username": "string",
  "password": "string"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "user_id": 123456,
    "username": "john_doe",
    "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
    "expires_at": "2023-05-02T10:00:00Z"
  }
}
```

### 3.3 用户登出

**请求URL:** `POST /api/v1/users/logout`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success"
}
```

## 4. 会议管理接口

### 4.1 创建会议

**请求URL:** `POST /api/v1/meetings`

**请求头:**
```
Authorization: Bearer {token}
```

**请求参数:**
```json
{
  "title": "string",
  "description": "string",
  "max_participants": 100,
  "start_time": "2023-05-01T10:00:00Z"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "meeting_id": "550e8400-e29b-41d4-a716-446655440000",
    "title": "Weekly Team Meeting",
    "host_user_id": 123456,
    "invite_code": "ABC123XYZ",
    "created_at": "2023-05-01T10:00:00Z"
  }
}
```

### 4.2 获取会议详情

**请求URL:** `GET /api/v1/meetings/{meeting_id}`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "meeting_id": "550e8400-e29b-41d4-a716-446655440000",
    "title": "Weekly Team Meeting",
    "description": "Team weekly sync-up meeting",
    "host_user_id": 123456,
    "host_nickname": "John Doe",
    "max_participants": 100,
    "current_participants": 5,
    "start_time": "2023-05-01T10:00:00Z",
    "created_at": "2023-05-01T09:00:00Z"
  }
}
```

### 4.3 结束会议

**请求URL:** `DELETE /api/v1/meetings/{meeting_id}`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success"
}
```

## 5. 邀请码接口

### 5.1 验证邀请码

**请求URL:** `POST /api/v1/invitations/validate`

**请求参数:**
```json
{
  "invite_code": "string"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "meeting_id": "550e8400-e29b-41d4-a716-446655440000",
    "title": "Weekly Team Meeting",
    "host_nickname": "John Doe",
    "max_participants": 100,
    "current_participants": 5
  }
}
```

### 5.2 生成新的邀请码

**请求URL:** `POST /api/v1/invitations`

**请求头:**
```
Authorization: Bearer {token}
```

**请求参数:**
```json
{
  "meeting_id": "550e8400-e29b-41d4-a716-446655440000",
  "expires_in": 60, // 过期时间（分钟）
  "max_uses": 10    // 最大使用次数
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "invite_code": "DEF456UVW",
    "expires_at": "2023-05-01T11:00:00Z",
    "max_uses": 10,
    "used_count": 0
  }
}
```

## 6. 会议参与接口

### 6.1 加入会议

**请求URL:** `POST /api/v1/meetings/{meeting_id}/join`

**请求头:**
```
Authorization: Bearer {token}
```

**请求参数:**
```json
{
  "invite_code": "string"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "participant_id": 789012,
    "meeting_id": "550e8400-e29b-41d4-a716-446655440000",
    "user_id": 123456,
    "role": "participant",
    "join_time": "2023-05-01T10:05:00Z",
    "webrtc_config": {
      "signaling_url": "wss://signal.example.com/ws",
      "turn_servers": ["turn:turn.example.com:3478"],
      "ice_servers": ["stun:stun.example.com:3478"]
    }
  }
}
```

### 6.2 离开会议

**请求URL:** `POST /api/v1/meetings/{meeting_id}/leave`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success"
}
```

### 6.3 获取会议参与者列表

**请求URL:** `GET /api/v1/meetings/{meeting_id}/participants`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": [
    {
      "participant_id": 789012,
      "user_id": 123456,
      "username": "john_doe",
      "nickname": "John Doe",
      "role": "host",
      "join_time": "2023-05-01T10:00:00Z",
      "is_muted": false,
      "is_video_on": true
    },
    {
      "participant_id": 789013,
      "user_id": 123457,
      "username": "jane_smith",
      "nickname": "Jane Smith",
      "role": "participant",
      "join_time": "2023-05-01T10:05:00Z",
      "is_muted": true,
      "is_video_on": false
    }
  ]
}
```

## 7. 聊天接口

### 7.1 发送消息

**请求URL:** `POST /api/v1/meetings/{meeting_id}/messages`

**请求头:**
```
Authorization: Bearer {token}
```

**请求参数:**
```json
{
  "message_type": "text", // text, image, file
  "content": "Hello everyone!"
}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "message_id": 987654,
    "sender_user_id": 123456,
    "sender_nickname": "John Doe",
    "message_type": "text",
    "content": "Hello everyone!",
    "sent_at": "2023-05-01T10:10:00Z"
  }
}
```

### 7.2 获取消息历史

**请求URL:** `GET /api/v1/meetings/{meeting_id}/messages`

**请求头:**
```
Authorization: Bearer {token}
```

**查询参数:**
- `limit`: int (默认20)
- `before_id`: int64 (可选，获取指定ID之前的消息)

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": [
    {
      "message_id": 987654,
      "sender_user_id": 123456,
      "sender_nickname": "John Doe",
      "message_type": "text",
      "content": "Hello everyone!",
      "sent_at": "2023-05-01T10:10:00Z"
    },
    {
      "message_id": 987655,
      "sender_user_id": 123457,
      "sender_nickname": "Jane Smith",
      "message_type": "text",
      "content": "Hi John!",
      "sent_at": "2023-05-01T10:10:30Z"
    }
  ]
}
```

## 8. 录制接口

### 8.1 开始录制

**请求URL:** `POST /api/v1/meetings/{meeting_id}/recordings/start`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "recording_id": 111222,
    "started_at": "2023-05-01T10:15:00Z"
  }
}
```

### 8.2 停止录制

**请求URL:** `POST /api/v1/meetings/{meeting_id}/recordings/stop`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": {
    "recording_id": 111222,
    "file_url": "https://storage.example.com/recordings/550e8400-e29b-41d4-a716-446655440000.mp4",
    "file_size": 1024000,
    "duration": 1800,
    "ended_at": "2023-05-01T10:45:00Z"
  }
}
```

### 8.3 获取录制列表

**请求URL:** `GET /api/v1/meetings/{meeting_id}/recordings`

**请求头:**
```
Authorization: Bearer {token}
```

**响应示例:**
```json
{
  "code": 200,
  "message": "success",
  "data": [
    {
      "recording_id": 111222,
      "file_url": "https://storage.example.com/recordings/550e8400-e29b-41d4-a716-446655440000.mp4",
      "file_size": 1024000,
      "duration": 1800,
      "created_at": "2023-05-01T10:45:00Z",
      "created_by_nickname": "John Doe"
    }
  ]
}
```

## 9. WebSocket信令接口

### 9.1 连接地址
```
WebSocket连接地址: wss://domain.com/signaling/ws
```

**连接参数:**
- `token`: 用户认证令牌
- `meeting_id`: 会议ID

### 9.2 信令消息格式
```json
{
  "type": "string", // 消息类型
  "from": "string", // 发送者ID
  "to": "string",   // 接收者ID（可选，不填则广播）
  "data": "object"  // 消息数据
}
```

### 9.3 信令消息类型

1. **offer**: WebRTC连接提议
```json
{
  "type": "offer",
  "from": "user123",
  "data": {
    "sdp": "v=0\r\no=- 123456 2 IN IP4 127.0.0.1..."
  }
}
```

2. **answer**: WebRTC连接应答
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

3. **candidate**: ICE候选信息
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

4. **join**: 用户加入通知
```json
{
  "type": "join",
  "from": "server",
  "data": {
    "user_id": "user789",
    "nickname": "Alice"
  }
}
```

5. **leave**: 用户离开通知
```json
{
  "type": "leave",
  "from": "server",
  "data": {
    "user_id": "user789"
  }
}
```

6. **mute**: 音频静音状态变更
```json
{
  "type": "mute",
  "from": "user123",
  "data": {
    "is_muted": true
  }
}
```

7. **video**: 视频开关状态变更
```json
{
  "type": "video",
  "from": "user123",
  "data": {
    "is_video_on": false
  }
}
```

8. **screen_share**: 屏幕共享状态变更
```json
{
  "type": "screen_share",
  "from": "user123",
  "data": {
    "is_sharing": true
  }
}
```

9. **chat**: 聊天消息
```json
{
  "type": "chat",
  "from": "user123",
  "data": {
    "message": "Hello everyone!"
  }
}
```

10. **kick**: 踢出用户通知
```json
{
  "type": "kick",
  "from": "server",
  "data": {
    "reason": "违反会议规则"
  }
}
```

## 10. 错误响应格式

所有API错误响应遵循统一格式：

```json
{
  "code": 400,
  "message": "请求参数错误",
  "error_details": {
    "field": "username",
    "reason": "用户名不能为空"
  }
}
```

## 11. 安全考虑

1. 所有API请求必须通过HTTPS传输
2. 敏感操作需要验证用户身份
3. 对用户输入进行严格的验证和过滤
4. 实施适当的速率限制防止滥用
5. 定期轮换API密钥和访问令牌