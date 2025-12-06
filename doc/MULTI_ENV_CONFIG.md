# 多环境配置使用指南

## 概述

项目支持多环境配置，通过YAML文件管理不同环境的配置。配置加载优先级（从低到高）：
1. 默认值（代码中定义）
2. 基础配置文件（`config.yaml`）
3. 环境特定配置文件（`config.{env}.yaml`）
4. 环境变量（最高优先级）

## 环境类型

支持以下环境：
- **dev**: 开发环境（默认）
- **staging**: 预发布环境
- **prod**: 生产环境

## 配置文件结构

```
config/backend/
├── config.yaml          # 基础配置文件（所有环境通用）
├── config.dev.yaml      # 开发环境配置
├── config.staging.yaml  # 预发布环境配置
└── config.prod.yaml     # 生产环境配置
```

## 使用方法

### 1. 设置环境变量

通过 `MEETING_ENV` 或 `APP_ENV` 环境变量指定环境：

```bash
# 使用 MEETING_ENV
export MEETING_ENV=dev
./backend/bin/server

# 或使用 APP_ENV
export APP_ENV=staging
./backend/bin/server

# 生产环境
export MEETING_ENV=prod
./backend/bin/server
```

### 2. 配置文件继承

环境特定配置文件会继承基础配置文件，只覆盖需要修改的配置项。

**示例：**

`config.yaml` (基础配置):
```yaml
server:
  port: 8080
  mode: debug

database:
  host: localhost
  port: 5432
```

`config.prod.yaml` (生产环境):
```yaml
server:
  mode: release  # 只覆盖mode，port继承自基础配置

database:
  host: prod-db.example.com  # 只覆盖host，port继承自基础配置
```

最终生产环境配置：
- `server.port`: 8080 (来自基础配置)
- `server.mode`: release (来自生产环境配置)
- `database.host`: prod-db.example.com (来自生产环境配置)
- `database.port`: 5432 (来自基础配置)

### 3. 环境变量覆盖

环境变量具有最高优先级，可以覆盖任何配置文件中的值。

**环境变量命名规则：**
- 前缀：`MEETING_`
- 格式：`MEETING_{SECTION}_{KEY}` (全大写，下划线分隔)

**示例：**

```bash
# 覆盖服务器端口
export MEETING_SERVER_PORT=9090

# 覆盖数据库主机
export MEETING_DATABASE_HOST=localhost

# 覆盖JWT密钥
export MEETING_JWT_SECRET=your-secret-key-here
```

**支持的环境变量：**

| 环境变量 | 配置项 | 说明 |
|---------|--------|------|
| `MEETING_ENV` | - | 指定环境（dev/staging/prod） |
| `MEETING_SERVER_PORT` | `server.port` | 服务器端口 |
| `MEETING_SERVER_MODE` | `server.mode` | 服务器模式（debug/release） |
| `MEETING_DATABASE_HOST` | `database.host` | 数据库主机 |
| `MEETING_DATABASE_PORT` | `database.port` | 数据库端口 |
| `MEETING_DATABASE_USER` | `database.user` | 数据库用户 |
| `MEETING_DATABASE_PASSWORD` | `database.password` | 数据库密码 |
| `MEETING_DATABASE_DBNAME` | `database.dbname` | 数据库名称 |
| `MEETING_DATABASE_SSLMODE` | `database.sslmode` | SSL模式 |
| `MEETING_REDIS_ADDR` | `redis.addr` | Redis地址 |
| `MEETING_REDIS_PASSWORD` | `redis.password` | Redis密码 |
| `MEETING_REDIS_DB` | `redis.db` | Redis数据库编号 |
| `MEETING_JWT_SECRET` | `jwt.secret` | JWT密钥 |
| `MEETING_JWT_EXPIRE` | `jwt.expire` | JWT过期时间（秒） |
| `MEETING_LOG_LEVEL` | `log.level` | 日志级别 |
| `MEETING_LOG_FORMAT` | `log.format` | 日志格式（text/json） |
| `MEETING_RECORDING_STORAGE_PATH` | `recording.storage_path` | 录制文件存储路径 |

## 配置示例

### 开发环境

```bash
# 使用默认配置（dev环境）
export MEETING_ENV=dev
./backend/bin/server
```

或直接运行（默认就是dev环境）：
```bash
./backend/bin/server
```

### 预发布环境

```bash
export MEETING_ENV=staging
export MEETING_DATABASE_HOST=staging-db.example.com
export MEETING_DATABASE_PASSWORD=staging-password
export MEETING_JWT_SECRET=staging-secret-key
./backend/bin/server
```

### 生产环境

```bash
export MEETING_ENV=prod
export MEETING_DATABASE_HOST=prod-db.example.com
export MEETING_DATABASE_PASSWORD=prod-password
export MEETING_JWT_SECRET=prod-secret-key-very-strong
export MEETING_REDIS_ADDR=prod-redis.example.com:6379
export MEETING_REDIS_PASSWORD=prod-redis-password
./backend/bin/server
```

## Docker 使用

在Docker中，可以通过环境变量传递配置：

```dockerfile
# Dockerfile
ENV MEETING_ENV=prod

# docker-compose.yml
services:
  backend:
    image: meeting-app:latest
    environment:
      - MEETING_ENV=prod
      - MEETING_DATABASE_HOST=db
      - MEETING_DATABASE_PASSWORD=${DB_PASSWORD}
      - MEETING_JWT_SECRET=${JWT_SECRET}
```

## Kubernetes 使用

在Kubernetes中，使用ConfigMap和Secret：

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: meeting-config
data:
  MEETING_ENV: "prod"
  MEETING_SERVER_PORT: "8080"
  MEETING_LOG_LEVEL: "warn"
  MEETING_LOG_FORMAT: "json"

---
apiVersion: v1
kind: Secret
metadata:
  name: meeting-secrets
type: Opaque
stringData:
  MEETING_DATABASE_PASSWORD: "your-password"
  MEETING_JWT_SECRET: "your-secret"
  MEETING_REDIS_PASSWORD: "your-redis-password"
```

## 最佳实践

### 1. 敏感信息管理

**不要**在配置文件中硬编码敏感信息（密码、密钥等）：
```yaml
# ❌ 错误：不要这样做
jwt:
  secret: "my-secret-key"  # 不要硬编码密钥
```

**应该**使用环境变量：
```bash
# ✅ 正确：使用环境变量
export MEETING_JWT_SECRET=your-secret-key
```

### 2. 配置文件版本控制

- ✅ 将 `config.yaml` 和 `config.dev.yaml` 提交到版本控制
- ✅ 将 `config.staging.yaml` 和 `config.prod.yaml` 的模板提交到版本控制
- ❌ 不要将包含真实密码的配置文件提交到版本控制
- ✅ 使用 `.gitignore` 忽略包含敏感信息的本地配置文件

### 3. 环境隔离

- 开发环境：使用本地数据库和Redis
- 预发布环境：使用独立的数据库和Redis实例
- 生产环境：使用生产数据库和Redis，所有敏感信息通过环境变量设置

### 4. 配置验证

启动时检查关键配置：
```go
// 在生产环境中，确保关键配置已设置
if cfg.Server.Mode != "release" && os.Getenv("MEETING_ENV") == "prod" {
    log.Fatal("Production environment must use release mode")
}
```

## 故障排查

### 1. 配置文件未找到

如果看到错误：`failed to read config file`

检查：
- 配置文件路径是否正确
- 环境变量 `MEETING_ENV` 是否正确设置
- 文件权限是否正确

### 2. 配置未生效

检查配置加载优先级：
1. 确认环境变量是否正确设置
2. 确认环境特定配置文件是否存在
3. 确认基础配置文件是否存在

### 3. 环境变量未生效

检查：
- 环境变量名称是否正确（`MEETING_` 前缀）
- 环境变量是否在程序启动前设置
- 是否使用了正确的环境变量格式（全大写，下划线分隔）

## 相关文件

- `backend/internal/config/config.go` - 配置加载逻辑
- `config/backend/config.yaml` - 基础配置文件
- `config/backend/config.dev.yaml` - 开发环境配置
- `config/backend/config.staging.yaml` - 预发布环境配置
- `config/backend/config.prod.yaml` - 生产环境配置





