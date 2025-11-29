# 快速测试指南

## 前置条件

1. **后端服务器运行**
   ```bash
   cd backend
   ./bin/server
   ```
   确保服务器运行在 `http://localhost:8080`

2. **数据库已初始化**
   - 确保 PostgreSQL 数据库已创建
   - 确保表结构已初始化

## 快速测试步骤

### 步骤 1: 测试后端 API

```bash
cd backend
python3 scripts/test_api_refactored.py
```

应该看到所有 API 测试通过。

### 步骤 2: 测试 WebSocket 信令

```bash
cd backend
python3 scripts/test_websocket_refactored.py
```

应该看到 WebSocket 连接和信令测试通过。

### 步骤 3: 测试 SFU 功能

```bash
cd backend
python3 scripts/test_sfu.py
```

应该看到 SFU 功能测试通过。

### 步骤 4: 运行 Flutter 应用

```bash
cd frontend
flutter run
```

### 步骤 5: 功能测试

#### 5.1 注册和登录
1. 打开应用，应该看到登录界面
2. 点击"还没有账号？立即注册"
3. 填写注册信息并注册
4. 应该自动登录并跳转到主页

#### 5.2 创建会议
1. 在主页点击"创建会议"
2. 填写会议信息
3. 点击"创建会议"
4. 应该进入会议界面，看到本地视频

#### 5.3 加入会议（需要两个客户端）

**客户端 A（创建者）:**
1. 创建会议
2. 记录会议ID（可以从后端日志或数据库中获取）

**获取邀请码:**
```bash
# 使用 API 创建邀请码（需要先登录获取 token）
curl -X POST http://localhost:8080/api/v1/meetings/{meeting_id}/invitations \
  -H "Authorization: Bearer {token}" \
  -H "Content-Type: application/json" \
  -d '{"expires_in": 60, "max_uses": 10}'
```

**客户端 B（加入者）:**
1. 在另一个设备/浏览器运行应用
2. 登录（可以是不同用户）
3. 点击"加入会议"
4. 输入会议ID和邀请码
5. 点击"加入会议"
6. 应该进入会议界面

#### 5.4 测试视频通话
- 两个客户端都应该看到对方的视频
- 测试静音/取消静音
- 测试开启/关闭视频
- 测试聊天功能

## 常见问题排查

### 问题 1: 后端服务器无法启动
- 检查端口 8080 是否被占用
- 检查数据库连接配置
- 查看后端日志

### 问题 2: Flutter 应用无法连接后端
- 检查 `api_config.dart` 中的服务器地址
- 确保后端服务器正在运行
- 检查防火墙设置

### 问题 3: WebSocket 连接失败
- 检查后端 WebSocket 服务
- 检查 Token 是否有效
- 查看后端日志

### 问题 4: 无法获取摄像头/麦克风
- 检查应用权限
- 确保设备支持
- 检查其他应用是否占用

### 问题 5: 视频不显示
- 检查 WebRTC 连接
- 查看浏览器控制台（Web 端）
- 查看后端日志

## 调试技巧

### 查看后端日志
后端服务器会在控制台输出详细日志，包括：
- API 请求
- WebSocket 连接
- WebRTC 信令
- 错误信息

### 查看 Flutter 日志
```bash
flutter run --verbose
```

### 使用浏览器开发者工具（Web 端）
- 打开开发者工具
- 查看 Network 标签
- 查看 Console 标签
- 使用 `chrome://webrtc-internals/` 查看 WebRTC 状态

## 测试检查清单

- [ ] 后端服务器启动成功
- [ ] API 测试通过
- [ ] WebSocket 测试通过
- [ ] SFU 测试通过
- [ ] Flutter 应用启动成功
- [ ] 用户注册/登录成功
- [ ] 创建会议成功
- [ ] 加入会议成功
- [ ] 视频显示正常
- [ ] 音频传输正常
- [ ] 聊天功能正常
- [ ] 离开会议正常

## 性能测试

### 多客户端测试
1. 启动 3-5 个客户端
2. 都加入同一个会议
3. 检查视频流畅度
4. 检查资源使用

### 长时间运行测试
1. 运行会议 30 分钟以上
2. 检查内存使用
3. 检查连接稳定性

## 下一步

如果所有测试通过，可以：
1. 优化用户体验
2. 添加更多功能
3. 性能优化
4. 部署到生产环境

