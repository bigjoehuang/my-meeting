# API 测试脚本使用说明

## 概述

本目录包含用于测试所有 API 接口的测试脚本，支持重复运行。

## 脚本说明

### 1. test_api.sh (Bash 脚本)

使用 curl 命令测试所有 API 接口。

**使用方法：**
```bash
cd backend
./scripts/test_api.sh
```

**自定义 API 地址：**
```bash
API_BASE_URL=http://localhost:8080/api/v1 ./scripts/test_api.sh
```

### 2. test_api.py (Python 脚本)

使用 Python requests 库测试所有 API 接口，JSON 处理更友好。

**前置要求：**
```bash
pip install requests
```

**使用方法：**
```bash
cd backend
python3 scripts/test_api.py
```

**自定义 API 地址：**
修改脚本中的 `API_BASE_URL` 变量。

## 测试覆盖的接口

### 用户相关
1. ✅ `POST /api/v1/users/register` - 用户注册
2. ✅ `POST /api/v1/users/login` - 用户登录
3. ✅ `GET /api/v1/users/:id` - 获取用户信息

### 会议相关
4. ✅ `POST /api/v1/meetings` - 创建会议
5. ✅ `GET /api/v1/meetings/:id` - 获取会议详情
6. ✅ `POST /api/v1/meetings/:id/invitations` - 创建邀请码
7. ✅ `POST /api/v1/meetings/:id/join` - 加入会议
8. ✅ `GET /api/v1/meetings/:id/participants` - 获取参与者列表

### 聊天相关
9. ✅ `POST /api/v1/meetings/:id/messages` - 发送消息
10. ✅ `GET /api/v1/meetings/:id/messages` - 获取消息列表
11. ✅ `DELETE /api/v1/meetings/:id/messages/:messageId` - 删除消息

### 录制相关
12. ✅ `GET /api/v1/meetings/:id/recordings` - 获取录制列表

## 测试流程

1. **检查服务器连接** - 验证服务器是否运行
2. **用户注册** - 创建测试用户（使用时间戳确保唯一性）
3. **用户登录** - 获取 JWT token
4. **获取用户信息** - 验证认证中间件
5. **创建会议** - 创建测试会议
6. **获取会议详情** - 验证会议创建成功
7. **创建邀请码** - 为会议创建邀请码
8. **加入会议** - 使用邀请码加入会议
9. **获取参与者列表** - 验证加入成功
10. **发送消息** - 在会议中发送消息
11. **获取消息列表** - 验证消息发送成功
12. **删除消息** - 删除测试消息
13. **获取录制列表** - 验证录制接口

## 可重复运行

测试脚本设计为可重复运行：

- **唯一用户名**：每次运行使用时间戳生成唯一的用户名和邮箱
- **自动清理**：测试完成后自动清理临时文件（Bash 脚本）
- **独立测试数据**：每次运行创建新的测试数据，不会影响之前的测试

## 测试结果

测试脚本会输出：
- ✅ 绿色：测试通过
- ✗ 红色：测试失败
- 黄色：测试进行中

最后会显示测试结果汇总：
```
==========================================
  测试结果汇总
==========================================
通过: 12
失败: 0
总计: 12
```

## 故障排查

### 1. 服务器未运行
```
✗ 无法连接到服务器，请确保服务器正在运行
```
**解决方案：** 启动服务器
```bash
cd backend
go run cmd/server/main.go
# 或
./bin/server
```

### 2. 数据库连接失败
如果服务器启动失败，检查数据库配置和连接。

### 3. 认证失败
如果认证相关测试失败，检查：
- JWT secret 配置是否正确
- Token 是否有效
- 请求头格式是否正确

### 4. 测试数据冲突
如果遇到用户名已存在的错误，这是正常的（如果快速重复运行）。脚本使用时间戳生成唯一用户名，通常不会冲突。

## 示例输出

```
==========================================
  API 接口测试脚本
==========================================

Testing: 检查服务器连接
✓ 服务器连接正常

Testing: 用户注册
✓ 用户注册成功 (User ID: 1)

Testing: 用户登录
✓ 登录成功，获取到 Token

Testing: 获取用户信息
✓ 获取用户信息成功

...

==========================================
  测试结果汇总
==========================================
通过: 12
失败: 0
总计: 12
```

## 注意事项

1. **数据库状态**：确保数据库已初始化并运行
2. **服务器地址**：默认使用 `http://localhost:8080`，可根据需要修改
3. **网络连接**：确保可以访问服务器
4. **依赖安装**：Python 脚本需要安装 `requests` 库

## 持续集成

这些脚本可以集成到 CI/CD 流程中：

```yaml
# .github/workflows/test.yml
- name: Test API
  run: |
    cd backend
    ./scripts/test_api.sh
```

