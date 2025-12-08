# 音频对话效果自动测试

## 概述

`test_audio_conversation.py` 是一个自动化测试脚本，用于测试会议系统中的音频对话效果，包括：

- 自动创建会议和邀请码
- 自动创建多个用户并加入会议
- 建立 WebSocket 连接
- 测试音频静音/取消静音状态同步
- 测试聊天消息发送和接收

## 前置要求

1. **Python 环境**
   - Python 3.6+
   - 安装 `websocket-client` 库：
     ```bash
     pip install websocket-client
     ```

2. **服务器运行**
   - 后端服务器需要运行在 `http://localhost:8080`
   - WebSocket 服务需要运行在 `ws://localhost:8080/signaling/ws`

## 使用方法

### 基本使用

```bash
cd backend
python3 scripts/test_audio_conversation.py
```

### 使用 Conda 环境（推荐）

```bash
cd backend
conda activate meeting-app-test
python3 scripts/test_audio_conversation.py
```

## 测试流程

脚本会自动执行以下步骤：

1. **创建测试会议**
   - 创建主持人用户
   - 创建测试会议
   - 生成邀请码

2. **创建多个用户并加入会议**
   - 默认创建 3 个测试用户
   - 每个用户自动注册、登录并加入会议

3. **建立 WebSocket 连接**
   - 为每个用户建立 WebSocket 连接
   - 等待所有连接稳定

4. **测试音频状态同步**
   - 用户1 执行静音操作
   - 验证其他用户收到静音状态
   - 用户1 取消静音
   - 用户2 和用户3 执行静音/取消静音操作
   - 验证状态同步效果

5. **测试聊天消息**
   - 每个用户发送聊天消息
   - 验证消息接收和同步

6. **清理资源**
   - 关闭所有 WebSocket 连接
   - 清理测试数据

## 测试输出示例

```
============================================================
自动测试：入会并使用音频对话效果
============================================================

Testing: 创建测试会议
✓ 主持人用户创建成功 (User ID: 123)
✓ 会议创建成功 (Meeting ID: 456)
✓ 邀请码创建成功: ABC123

Testing: 测试音频对话效果
ℹ 创建 3 个测试用户并加入会议...
ℹ 建立 WebSocket 连接...
ℹ 等待所有用户同步...
Testing: 测试音频静音/取消静音状态同步
ℹ 用户1 执行静音操作...
ℹ 用户1 发送音频状态: 静音
ℹ 用户2 收到音频状态更新 (来自: 123): 静音
ℹ 用户3 收到音频状态更新 (来自: 123): 静音
✓ 所有用户收到用户1的静音状态 (2/2)
...

============================================================
  测试结果汇总
============================================================
通过: 8
失败: 0
总计: 8

✓ 所有测试通过！音频对话效果测试成功
```

## 测试验证点

脚本会验证以下功能：

1. ✅ **会议创建**：成功创建会议和邀请码
2. ✅ **用户加入**：多个用户成功加入会议
3. ✅ **WebSocket 连接**：所有用户成功建立连接
4. ✅ **音频状态同步**：静音/取消静音状态正确同步到所有用户
5. ✅ **消息发送**：所有用户成功发送聊天消息
6. ✅ **消息接收**：用户成功接收其他用户的消息（80%+ 接收率）

## 自定义配置

可以在脚本中修改以下配置：

```python
# 修改测试用户数量
num_users = 3  # 默认 3 个用户

# 修改 API 地址
API_BASE_URL = "http://localhost:8080/api/v1"
WS_BASE_URL = "ws://localhost:8080/signaling/ws"
```

## 故障排查

### 连接失败

如果遇到连接失败：

1. **检查服务器是否运行**
   ```bash
   curl http://localhost:8080/api/v1
   ```

2. **检查 WebSocket 服务**
   ```bash
   # 使用 wscat 测试
   wscat -c "ws://localhost:8080/signaling/ws?token=YOUR_TOKEN&meeting_id=YOUR_MEETING_ID"
   ```

### 消息接收失败

如果消息接收验证失败：

1. 检查 WebSocket 连接是否稳定
2. 检查服务器日志，查看是否有错误
3. 增加等待时间（在脚本中修改 `time.sleep()` 的值）

### 依赖问题

如果遇到依赖问题：

```bash
# 使用 conda 环境（推荐）
conda env create -f environment.yml
conda activate meeting-app-test

# 或使用 pip
pip install websocket-client
```

## 与其他测试脚本的区别

| 脚本 | 功能 | 特点 |
|------|------|------|
| `test_api_refactored.py` | API 接口测试 | 测试 HTTP API |
| `test_websocket_refactored.py` | WebSocket 基础测试 | 测试单个用户的 WebSocket |
| `test_audio_conversation.py` | **音频对话效果测试** | **测试多用户音频状态同步** |

## 注意事项

1. **测试数据**：脚本会自动创建测试用户和会议，测试完成后不会自动清理（可手动清理）

2. **并发连接**：脚本会同时建立多个 WebSocket 连接，确保服务器支持并发连接

3. **消息同步**：由于网络延迟，消息接收验证允许 80% 的接收率

4. **资源清理**：脚本会在结束时关闭所有连接，但如果异常退出，可能需要手动清理

## 扩展测试

可以基于此脚本扩展更多测试场景：

- 测试视频状态同步
- 测试屏幕共享状态
- 测试 WebRTC 连接建立
- 测试大量用户同时加入会议
- 测试网络断开重连

## 相关文档

- [测试框架使用指南](README_TESTING.md)
- [WebSocket 测试指南](WEBSOCKET_TEST_README.md)
- [API 测试说明](README.md)


