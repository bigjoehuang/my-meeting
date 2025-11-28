# API 测试指南

## 快速开始

### 1. 启动服务器

```bash
cd backend
make run
# 或
go run cmd/server/main.go
# 或
./bin/server
```

### 2. 运行测试

**使用 Bash 脚本（推荐）：**
```bash
cd backend
./scripts/test_api.sh
```

**使用 Makefile：**
```bash
cd backend
make test-api-sh    # Bash 脚本
make test-api-py    # Python 脚本（需要安装 requests）
```

## 测试脚本说明

### Bash 脚本 (test_api.sh)

- ✅ 无需额外依赖（只需要 curl）
- ✅ 支持所有操作系统
- ✅ 自动清理临时文件
- ✅ 彩色输出，易于阅读

### Python 脚本 (test_api.py)

- ✅ JSON 处理更友好
- ✅ 错误信息更详细
- ⚠️ 需要安装 `requests` 库

**安装 requests：**
```bash
pip3 install requests
```

## 测试覆盖

测试脚本会依次测试以下接口：

1. ✅ 用户注册
2. ✅ 用户登录（获取 JWT token）
3. ✅ 获取用户信息（验证认证）
4. ✅ 创建会议
5. ✅ 获取会议详情
6. ✅ 创建邀请码
7. ✅ 加入会议
8. ✅ 获取参与者列表
9. ✅ 发送消息
10. ✅ 获取消息列表
11. ✅ 删除消息
12. ✅ 获取录制列表

## 可重复运行

- 每次运行使用时间戳生成唯一的用户名和邮箱
- 测试数据相互独立，不会冲突
- 可以连续多次运行测试

## 自定义配置

### 修改 API 地址

**Bash 脚本：**
```bash
API_BASE_URL=http://localhost:8080/api/v1 ./scripts/test_api.sh
```

**Python 脚本：**
编辑 `scripts/test_api.py`，修改 `API_BASE_URL` 变量。

## 预期输出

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

Testing: 创建会议
✓ 创建会议成功 (Meeting ID: 1)

Testing: 获取会议详情
✓ 获取会议详情成功

Testing: 创建邀请码
✓ 创建邀请码成功 (Code: ABC123XY)

Testing: 加入会议
✓ 加入会议成功 (Participant ID: 1)

Testing: 获取参与者列表
✓ 获取参与者列表成功

Testing: 发送消息
✓ 发送消息成功 (Message ID: 1)

Testing: 获取消息列表
✓ 获取消息列表成功

Testing: 删除消息
✓ 删除消息成功

Testing: 获取录制列表
✓ 获取录制列表成功

==========================================
  测试结果汇总
==========================================
通过: 12
失败: 0
总计: 12
```

## 故障排查

### 问题 1: 服务器未运行

**错误信息：**
```
✗ 无法连接到服务器，请确保服务器正在运行
```

**解决方案：**
```bash
# 启动服务器
cd backend
make run
```

### 问题 2: 数据库连接失败

**错误信息：**
```
Failed to initialize database: ...
```

**解决方案：**
1. 确保 PostgreSQL 正在运行
2. 检查 `config/backend/config.yaml` 中的数据库配置
3. 确保数据库已创建并初始化表结构

### 问题 3: 认证失败

**错误信息：**
```
✗ 获取用户信息失败 (HTTP 401): Invalid or expired token
```

**解决方案：**
- 检查 JWT secret 配置
- 确保 token 格式正确（Bearer <token>）

### 问题 4: 用户名已存在

**说明：** 如果快速连续运行测试，可能会遇到用户名冲突。脚本使用时间戳生成唯一用户名，通常不会发生。

## 手动测试示例

### 1. 用户注册

```bash
curl -X POST http://localhost:8080/api/v1/users/register \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "email": "test@example.com",
    "password": "password123",
    "nickname": "Test User"
  }'
```

### 2. 用户登录

```bash
curl -X POST http://localhost:8080/api/v1/users/login \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "password": "password123"
  }'
```

### 3. 创建会议（需要 token）

```bash
curl -X POST http://localhost:8080/api/v1/meetings \
  -H "Authorization: Bearer YOUR_TOKEN_HERE" \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Test Meeting",
    "description": "This is a test",
    "max_participants": 10
  }'
```

## CI/CD 集成

可以在 CI/CD 流程中使用测试脚本：

```yaml
# .github/workflows/test.yml
name: API Tests

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Set up Go
        uses: actions/setup-go@v4
        with:
          go-version: '1.21'
      - name: Start server
        run: |
          cd backend
          go run cmd/server/main.go &
          sleep 5
      - name: Run API tests
        run: |
          cd backend
          ./scripts/test_api.sh
```

## 注意事项

1. **数据库状态**：确保数据库已初始化表结构
2. **服务器地址**：默认 `http://localhost:8080`
3. **网络连接**：确保可以访问服务器
4. **测试数据**：测试会创建真实数据，但使用唯一标识符避免冲突

