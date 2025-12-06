# 结构化日志迁移指南

## 概述

项目已集成 `logrus` 结构化日志库，替换了标准库的 `log` 包。所有日志现在支持结构化字段和JSON格式输出。

## 已完成

1. ✅ 创建了统一的日志模块 `internal/logger/logger.go`
2. ✅ 更新了配置系统支持日志配置
3. ✅ 更新了中间件使用结构化日志
4. ✅ 更新了主程序初始化日志
5. ✅ 更新了数据库相关日志

## 待完成

以下文件仍需要更新（使用标准 `log` 包）：

### Signaling 包
- `internal/signaling/client.go` - 需要替换所有 `log.Printf` 调用
- `internal/signaling/handler.go` - 需要替换 `log.Printf` 调用

### SFU 包
- `internal/sfu/sfu.go` - 需要替换 `log.Printf` 调用
- `internal/sfu/peer.go` - 需要替换 `log.Printf` 调用
- `internal/sfu/room.go` - 需要替换 `log.Printf` 调用

## 迁移模式

### 替换导入

**之前：**
```go
import "log"
```

**之后：**
```go
import "meeting-app/internal/logger"
```

### 替换日志调用

#### 简单日志

**之前：**
```go
log.Printf("Message: %v", value)
log.Println("Message")
```

**之后：**
```go
logger.Infof("Message: %v", value)
logger.Info("Message")
```

#### 带字段的结构化日志

**之前：**
```go
log.Printf("Client registered: UserID=%d, MeetingID=%s, Total=%d",
    userID, meetingID, total)
```

**之后：**
```go
logger.WithFields(map[string]interface{}{
    "user_id": userID,
    "meeting_id": meetingID,
    "total": total,
}).Info("Client registered")
```

#### 错误日志

**之前：**
```go
log.Printf("Error: %v", err)
```

**之后：**
```go
logger.WithError(err).Error("Operation failed")
// 或带上下文
logger.WithError(err).WithFields(map[string]interface{}{
    "context": "operation_name",
}).Error("Operation failed")
```

#### Debug 日志

**之前：**
```go
log.Printf("Debug: %v", value)
```

**之后：**
```go
logger.Debugf("Debug: %v", value)
// 或带字段
logger.WithField("key", value).Debug("Debug message")
```

## 日志级别

- `Debug` - 详细的调试信息
- `Info` - 一般信息（默认）
- `Warn` - 警告信息
- `Error` - 错误信息
- `Fatal` - 致命错误（会退出程序）

## 配置

日志配置在 `config/backend/config.yaml` 中：

```yaml
log:
  level: info  # debug, info, warn, error
  format: text # text (开发环境) 或 json (生产环境)
```

## 示例

### 完整迁移示例

**之前：**
```go
package signaling

import (
    "log"
    ...
)

func (c *Client) handleMessage(message *Message) {
    log.Printf("Handling offer from user %s in meeting %s", c.UserIDStr, c.MeetingID)
    
    if err != nil {
        log.Printf("Error creating peer: %v", err)
        return
    }
    
    log.Printf("Created peer %s for user %s", peer.ID, c.UserIDStr)
}
```

**之后：**
```go
package signaling

import (
    "meeting-app/internal/logger"
    ...
)

func (c *Client) handleMessage(message *Message) {
    logger.WithFields(map[string]interface{}{
        "user_id": c.UserIDStr,
        "meeting_id": c.MeetingID,
    }).Info("Handling offer")
    
    if err != nil {
        logger.WithError(err).WithFields(map[string]interface{}{
            "user_id": c.UserIDStr,
            "meeting_id": c.MeetingID,
        }).Error("Error creating peer")
        return
    }
    
    logger.WithFields(map[string]interface{}{
        "peer_id": peer.ID,
        "user_id": c.UserIDStr,
    }).Info("Created peer")
}
```

## 批量替换脚本

可以使用以下 sed 命令批量替换（谨慎使用，建议先备份）：

```bash
# 替换导入
sed -i '' 's/import "log"/import "meeting-app\/internal\/logger"/g' file.go

# 替换简单日志调用（需要手动检查）
# log.Printf -> logger.Infof
# log.Println -> logger.Info
# log.Fatalf -> logger.Fatalf
```

## 验证

迁移完成后，运行：

```bash
cd backend && go build ./...
```

确保没有编译错误。

## 日志输出示例

### Text 格式（开发环境）
```
INFO[2024-01-01T12:00:00Z] Client registered  meeting_id=abc123 total=5 user_id=1
ERROR[2024-01-01T12:00:01Z] Error creating peer  error="connection failed" meeting_id=abc123 user_id=1
```

### JSON 格式（生产环境）
```json
{"level":"info","timestamp":"2024-01-01T12:00:00Z","message":"Client registered","meeting_id":"abc123","total":5,"user_id":1}
{"level":"error","timestamp":"2024-01-01T12:00:01Z","message":"Error creating peer","error":"connection failed","meeting_id":"abc123","user_id":1}
```





