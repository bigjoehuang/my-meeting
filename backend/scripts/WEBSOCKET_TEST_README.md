# WebSocket 信令服务测试指南

## 测试脚本说明

提供了三种测试方式，可根据环境选择：

### 1. Python 脚本（推荐）- 使用 websocket-client

**文件：** `test_websocket_simple.py`

**前置要求：**
```bash
pip3 install websocket-client
```

**使用方法：**
```bash
cd backend
python3 scripts/test_websocket_simple.py
```

**特点：**
- ✅ 完整的自动化测试
- ✅ 测试所有消息类型
- ✅ 自动验证连接和消息
- ✅ 彩色输出，易于阅读

### 2. Bash 脚本 - 使用 wscat

**文件：** `test_websocket.sh`

**前置要求：**
```bash
npm install -g wscat
```

**使用方法：**
```bash
cd backend
./scripts/test_websocket.sh
```

**特点：**
- ✅ 提供手动测试命令
- ✅ 适合交互式测试
- ✅ 可以手动发送消息

### 3. Python 脚本（标准库版本）

**文件：** `test_websocket.py`

**特点：**
- ✅ 无需额外依赖
- ⚠️ 实现较复杂，可能不够稳定

## 测试流程

### 自动化测试（Python）

测试脚本会自动执行以下步骤：

1. **设置测试用户**
   - 注册新用户（使用时间戳确保唯一）
   - 登录获取 JWT token

2. **创建测试会议**
   - 创建新会议
   - 获取会议 ID

3. **WebSocket 连接测试**
   - 建立 WebSocket 连接
   - 验证连接成功

4. **接收 join 消息**
   - 验证服务器自动发送的 join 消息

5. **发送信令消息**
   - offer - WebRTC 连接提议
   - answer - WebRTC 连接应答
   - candidate - ICE 候选信息
   - mute - 音频静音状态
   - video - 视频开关状态
   - screen_share - 屏幕共享状态
   - chat - 聊天消息

6. **关闭连接**
   - 验证连接正常关闭

## 手动测试

### 使用 wscat

1. **获取 token 和 meeting_id**
   ```bash
   # 登录获取 token
   curl -X POST http://localhost:8080/api/v1/users/login \
     -H "Content-Type: application/json" \
     -d '{"username":"testuser","password":"password123"}'
   
   # 创建会议
   curl -X POST http://localhost:8080/api/v1/meetings \
     -H "Authorization: Bearer YOUR_TOKEN" \
     -H "Content-Type: application/json" \
     -d '{"title":"Test Meeting","max_participants":10}'
   ```

2. **连接 WebSocket**
   ```bash
   wscat -c "ws://localhost:8080/signaling/ws?token=YOUR_TOKEN&meeting_id=MEETING_ID"
   ```

3. **发送测试消息**
   ```json
   {"type":"offer","data":{"sdp":"test sdp"}}
   {"type":"chat","data":{"message":"Hello"}}
   {"type":"mute","data":{"is_muted":true}}
   ```

### 使用浏览器控制台

```javascript
// 1. 获取 token（通过登录 API）
const token = "YOUR_JWT_TOKEN";
const meetingId = "YOUR_MEETING_ID";

// 2. 建立连接
const ws = new WebSocket(
  `ws://localhost:8080/signaling/ws?token=${token}&meeting_id=${meetingId}`
);

// 3. 监听消息
ws.onmessage = (event) => {
  const message = JSON.parse(event.data);
  console.log("收到消息:", message);
};

// 4. 发送消息
ws.send(JSON.stringify({
  type: "offer",
  data: { sdp: "test sdp" }
}));
```

## 测试消息示例

### WebRTC 信令消息

```json
// Offer
{
  "type": "offer",
  "data": {
    "sdp": "v=0\r\no=- 123456789 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n"
  }
}

// Answer
{
  "type": "answer",
  "to": "user_id",
  "data": {
    "sdp": "v=0\r\no=- 987654321 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n"
  }
}

// Candidate
{
  "type": "candidate",
  "to": "user_id",
  "data": {
    "candidate": "candidate:1 1 UDP 2130706431 192.168.1.100 8998 typ host"
  }
}
```

### 状态消息

```json
// Mute
{
  "type": "mute",
  "data": {
    "is_muted": true
  }
}

// Video
{
  "type": "video",
  "data": {
    "is_video_on": false
  }
}

// Screen Share
{
  "type": "screen_share",
  "data": {
    "is_sharing": true
  }
}
```

### 聊天消息

```json
{
  "type": "chat",
  "data": {
    "message": "Hello everyone!"
  }
}
```

## 可重复测试

所有测试脚本都设计为可重复运行：

- ✅ **唯一用户名**：每次运行使用时间戳生成唯一的用户名
- ✅ **独立测试数据**：每次运行创建新的用户和会议
- ✅ **自动清理**：测试完成后清理临时文件

## 故障排查

### 1. 连接失败

**错误：** `WebSocket 连接失败`

**解决方案：**
- 确保服务器正在运行
- 检查端口是否正确（默认 8080）
- 验证 token 和 meeting_id 是否正确

### 2. 认证失败

**错误：** `Invalid token` 或 `Missing authentication token`

**解决方案：**
- 确保 token 有效（未过期）
- 检查 token 格式是否正确
- 重新登录获取新 token

### 3. 未收到 join 消息

**可能原因：**
- 连接建立后需要等待服务器处理
- 检查服务器日志
- 验证 meeting_id 是否存在

### 4. 消息发送失败

**可能原因：**
- 连接已断开
- 消息格式不正确
- 服务器处理错误

## 预期输出

### 成功输出示例

```
============================================================
  WebSocket 信令服务测试脚本
============================================================

Testing: 设置测试用户
✓ 测试用户设置成功

Testing: 设置测试会议
✓ 测试会议创建成功 (Meeting ID: 1)

Testing: WebSocket 连接测试
ℹ WebSocket 连接已建立
✓ WebSocket 连接成功

Testing: 接收 join 消息
ℹ 收到消息: join
✓ 成功接收 join 消息

Testing: 发送信令消息
✓ 成功发送所有消息 (7/7)

Testing: 关闭 WebSocket 连接
✓ WebSocket 连接已关闭

============================================================
  测试结果汇总
============================================================
通过: 5
失败: 0
总计: 5

所有测试通过！
```

## 多客户端测试

要测试多客户端场景，可以：

1. **打开多个终端**，分别运行测试脚本
2. **使用不同的用户**，连接到同一个会议
3. **验证消息广播**，确保所有客户端都能收到消息

## 持续集成

可以将测试脚本集成到 CI/CD 流程：

```yaml
- name: Test WebSocket
  run: |
    cd backend
    pip3 install websocket-client
    python3 scripts/test_websocket_simple.py
```

## 注意事项

1. **服务器运行**：确保服务器正在运行
2. **数据库连接**：确保数据库已初始化
3. **网络连接**：确保可以访问服务器
4. **依赖安装**：根据选择的测试方式安装相应依赖

