# 配置文件说明

## 文件结构

```
config/backend/
├── config.yaml          # 基础配置文件（所有环境通用）
├── config.dev.yaml      # 开发环境配置
├── config.staging.yaml  # 预发布环境配置
└── config.prod.yaml     # 生产环境配置
```

## 快速开始

### 开发环境（默认）

```bash
# 不需要设置环境变量，默认使用dev环境
./backend/bin/server
```

或显式设置：
```bash
export MEETING_ENV=dev
./backend/bin/server
```

### 预发布环境

```bash
export MEETING_ENV=staging
export MEETING_DATABASE_PASSWORD=your-password
export MEETING_JWT_SECRET=your-secret
./backend/bin/server
```

### 生产环境

```bash
export MEETING_ENV=prod
export MEETING_DATABASE_HOST=prod-db.example.com
export MEETING_DATABASE_PASSWORD=your-password
export MEETING_JWT_SECRET=your-strong-secret
export MEETING_REDIS_ADDR=prod-redis.example.com:6379
./backend/bin/server
```

## 配置优先级

1. **默认值**（代码中定义）
2. **基础配置**（`config.yaml`）
3. **环境配置**（`config.{env}.yaml`）
4. **环境变量**（最高优先级）

## 环境变量

所有配置项都可以通过环境变量覆盖，格式：`MEETING_{SECTION}_{KEY}`

例如：
- `MEETING_SERVER_PORT` → `server.port`
- `MEETING_DATABASE_HOST` → `database.host`
- `MEETING_JWT_SECRET` → `jwt.secret`

详细文档请查看：`backend/docs/MULTI_ENV_CONFIG.md`

