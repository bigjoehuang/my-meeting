# 结构化日志实现总结

## 已完成的工作

### 1. 核心日志模块 ✅
- 创建了 `internal/logger/logger.go`
- 集成了 `logrus` 日志库
- 支持 JSON 和 Text 两种格式
- 支持可配置的日志级别

### 2. 配置系统 ✅
- 在 `internal/config/config.go` 中添加了 `LogConfig`
- 在 `config/backend/config.yaml` 中添加了日志配置
- 支持通过环境变量覆盖配置

### 3. 中间件更新 ✅
- 更新了 `internal/middleware/logger.go` 使用结构化日志
- 添加了请求上下文信息（user_id, latency, status_code等）
- 改进了错误日志记录

### 4. 核心文件更新 ✅
- `cmd/server/main.go` - 初始化日志系统
- `internal/config/database.go` - 数据库连接日志
- `internal/app/database.go` - 数据库初始化日志
- `internal/signaling/hub.go` - 部分日志已更新

## 配置示例

### config.yaml
```yaml
log:
  level: info  # debug, info, warn, error
  format: text # text (开发) 或 json (生产)
```

### 环境变量
```bash
export MEETING_LOG_LEVEL=debug
export MEETING_LOG_FORMAT=json
```

## 使用示例

### 基本用法
```go
import "meeting-app/internal/logger"

// 简单日志
logger.Info("Server started")
logger.Errorf("Error: %v", err)

// 带字段的结构化日志
logger.WithFields(map[string]interface{}{
    "user_id": 123,
    "action": "login",
}).Info("User logged in")

// 错误日志
logger.WithError(err).Error("Operation failed")
```

### 在中间件中
```go
entry := logger.WithFields(map[string]interface{}{
    "status_code": statusCode,
    "method": method,
    "path": path,
    "latency_ms": latency.Milliseconds(),
})
entry.Info("HTTP Request")
```

## 日志输出格式

### Text 格式（开发环境）
```
INFO[2024-01-01T12:00:00Z] HTTP Request  ip=127.0.0.1 latency_ms=45 method=GET path=/api/v1/users status_code=200 user_id=1
```

### JSON 格式（生产环境）
```json
{
  "level": "info",
  "timestamp": "2024-01-01T12:00:00Z",
  "message": "HTTP Request",
  "ip": "127.0.0.1",
  "latency_ms": 45,
  "method": "GET",
  "path": "/api/v1/users",
  "status_code": 200,
  "user_id": 1
}
```

## 剩余工作

以下文件仍使用标准 `log` 包，需要逐步迁移：

1. `internal/signaling/client.go` - 约20个日志调用
2. `internal/signaling/handler.go` - 1个日志调用
3. `internal/sfu/sfu.go` - 2个日志调用
4. `internal/sfu/peer.go` - 1个日志调用
5. `internal/sfu/room.go` - 约10个日志调用

## 迁移指南

参考 `STRUCTURED_LOGGING_MIGRATION.md` 了解详细的迁移步骤和模式。

## 优势

1. **结构化数据** - 易于解析和查询
2. **上下文信息** - 自动包含请求上下文
3. **日志级别** - 可配置的日志级别
4. **格式选择** - 开发环境用text，生产环境用json
5. **易于集成** - 可与日志聚合系统（如ELK、Loki）集成

## 下一步

1. 完成剩余文件的日志迁移
2. 添加日志轮转配置
3. 集成日志聚合服务（可选）
4. 添加性能监控日志





