# JWT 认证中间件使用说明

## 概述

项目已实现基于 JWT (JSON Web Token) 的认证中间件，用于保护需要身份验证的 API 接口。

## 实现的功能

1. **JWT Token 生成** - 用户登录时生成 JWT token
2. **JWT Token 验证** - 中间件自动验证请求中的 token
3. **用户信息注入** - 验证成功后，将用户信息注入到 Gin Context 中

## 文件结构

```
backend/
├── internal/
│   ├── config/
│   │   └── jwt.go              # JWT 配置加载
│   └── middleware/
│       ├── auth.go              # 认证中间件
│       └── jwt.go               # JWT token 生成和验证工具
```

## 使用方法

### 1. 用户登录获取 Token

**请求：**
```bash
POST /api/v1/users/login
Content-Type: application/json

{
  "username": "testuser",
  "password": "password123"
}
```

**响应：**
```json
{
  "code": 200,
  "message": "Login successful",
  "data": {
    "user_id": 1,
    "username": "testuser",
    "email": "test@example.com",
    "nickname": "Test User",
    "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
    "expires_at": "2023-11-30T07:48:00Z"
  }
}
```

### 2. 使用 Token 访问受保护的接口

在请求头中添加 Authorization header：

```bash
Authorization: Bearer <your_token_here>
```

**示例：创建会议**
```bash
POST /api/v1/meetings
Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
Content-Type: application/json

{
  "title": "Team Meeting",
  "description": "Weekly sync",
  "max_participants": 10
}
```

## 受保护的接口

以下接口需要 JWT 认证：

- `GET /api/v1/users/:id` - 获取用户信息
- `POST /api/v1/meetings` - 创建会议
- `GET /api/v1/meetings/:id` - 获取会议详情
- `POST /api/v1/meetings/:id/invitations` - 创建邀请码
- `POST /api/v1/meetings/:id/join` - 加入会议
- `GET /api/v1/meetings/:id/participants` - 获取参与者列表
- `GET /api/v1/meetings/:id/recordings` - 获取录制列表
- `POST /api/v1/meetings/:id/messages` - 发送消息
- `GET /api/v1/meetings/:id/messages` - 获取消息
- `DELETE /api/v1/meetings/:id/messages/:messageId` - 删除消息

## 公开接口（无需认证）

- `POST /api/v1/users/register` - 用户注册
- `POST /api/v1/users/login` - 用户登录

## 在 Handler 中获取用户信息

认证成功后，用户信息会自动注入到 Gin Context 中：

```go
// 获取用户ID
userID := c.GetInt64("user_id")

// 获取用户名
username := c.GetString("username")
```

## 配置

JWT 配置在 `config/backend/config.yaml` 中：

```yaml
jwt:
  secret: meeting_app_secret_key  # JWT 签名密钥
  expire: 86400                    # Token 过期时间（秒），默认24小时
```

## Token 结构

JWT Token 包含以下信息：

- `user_id`: 用户ID
- `username`: 用户名
- `exp`: 过期时间
- `iat`: 签发时间

## 错误响应

### 缺少 Authorization Header
```json
{
  "error": "Authorization header is required"
}
```

### Token 格式错误
```json
{
  "error": "Invalid authorization header format"
}
```

### Token 无效或过期
```json
{
  "error": "Invalid or expired token"
}
```

## 安全建议

1. **生产环境**：请修改 `config.yaml` 中的 `jwt.secret` 为强随机字符串
2. **HTTPS**：在生产环境中使用 HTTPS 传输 token
3. **Token 存储**：客户端应安全存储 token（如使用 httpOnly cookie 或安全的本地存储）
4. **Token 刷新**：考虑实现 token 刷新机制

