# 错误处理统一化迁移指南

## 概述

项目已实现统一的错误处理系统，包括：
- 错误代码枚举 (`internal/errors/error_codes.go`)
- 应用错误类型 (`internal/errors/app_error.go`)
- 服务错误映射 (`internal/errors/service_error_mapper.go`)
- 统一的错误响应格式

## 新的错误响应格式

### 之前
```json
{
  "code": 400,
  "message": "Invalid request",
  "error": "detailed error message"
}
```

### 之后
```json
{
  "code": "VALIDATION_FAILED",
  "message": "Invalid request parameters",
  "details": "detailed error message (optional)"
}
```

## 迁移步骤

### 1. 更新导入

**之前：**
```go
import (
    "meeting-app/internal/middleware"
)
```

**之后：**
```go
import (
    "meeting-app/internal/errors"
    "meeting-app/internal/middleware"
)
```

### 2. 替换错误处理函数

#### 模式1: 验证错误
**之前：**
```go
if err := c.ShouldBindJSON(&req); err != nil {
    middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
    return
}
```

**之后：**
```go
if err := c.ShouldBindJSON(&req); err != nil {
    middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed, "Invalid request parameters")
    return
}
```

#### 模式2: 服务层错误
**之前：**
```go
user, err := h.userService.GetUserByID(id)
if err != nil {
    middleware.ErrorResponseJSON(c, http.StatusNotFound, "User not found", err)
    return
}
```

**之后：**
```go
user, err := h.userService.GetUserByID(id)
if err != nil {
    middleware.ErrorResponse(c, err)  // 自动映射错误代码
    return
}
```

#### 模式3: 特定错误代码
**之前：**
```go
if meeting.HostUserID != userID {
    middleware.ErrorResponseJSON(c, http.StatusForbidden, "Only the host can end the meeting", nil)
    return
}
```

**之后：**
```go
if meeting.HostUserID != userID {
    middleware.ErrorResponseWithCode(c, errors.ErrCodeNotHost, "Only the host can end the meeting")
    return
}
```

#### 模式4: 带详细信息的错误
**之前：**
```go
middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to create meeting", err)
```

**之后：**
```go
middleware.ErrorResponseWithDetails(c, errors.ErrCodeBadRequest, "Failed to create meeting", err.Error())
// 或使用自动映射
middleware.ErrorResponse(c, err)
```

## 错误代码参考

### 通用错误
- `ErrCodeInternalServer` - 内部服务器错误
- `ErrCodeInvalidRequest` - 无效请求
- `ErrCodeUnauthorized` - 未授权
- `ErrCodeForbidden` - 禁止访问
- `ErrCodeNotFound` - 资源未找到
- `ErrCodeValidationFailed` - 验证失败
- `ErrCodeBadRequest` - 错误请求

### 用户相关
- `ErrCodeUserNotFound` - 用户未找到
- `ErrCodeUserAlreadyExists` - 用户已存在
- `ErrCodeInvalidUsername` - 无效用户名
- `ErrCodeInvalidEmail` - 无效邮箱
- `ErrCodeWeakPassword` - 密码太弱
- `ErrCodeInvalidPassword` - 无效密码

### 会议相关
- `ErrCodeMeetingNotFound` - 会议未找到
- `ErrCodeMeetingNotActive` - 会议未激活
- `ErrCodeMeetingFull` - 会议已满
- `ErrCodeUserInOtherMeeting` - 用户已在其他会议中
- `ErrCodeNotHost` - 不是主持人
- `ErrCodeCannotModifySelf` - 不能修改自己

### 邀请相关
- `ErrCodeInvalidInviteCode` - 无效邀请码
- `ErrCodeInviteCodeExpired` - 邀请码已过期
- `ErrCodeInviteCodeUsed` - 邀请码已使用

## 批量替换脚本

可以使用以下sed命令进行批量替换（请先备份）：

```bash
# 替换验证错误
sed -i '' 's/middleware\.ErrorResponseJSON(c, http\.StatusBadRequest, "Invalid request parameters", err)/middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed, "Invalid request parameters")/g' file.go

# 替换服务错误（需要手动检查）
# middleware.ErrorResponseJSON(c, http.StatusNotFound, ".*", err) 
# -> middleware.ErrorResponse(c, err)
```

## 已完成迁移的文件

- ✅ `internal/middleware/error_handler.go`
- ✅ `internal/handler/user_handler.go`
- ✅ `internal/handler/helpers.go`
- ✅ `internal/handler/meeting_handler.go` (部分)

## 待迁移的文件

- ⏳ `internal/handler/meeting_handler.go` (剩余部分)
- ⏳ `internal/handler/chat_handler.go`

## 验证

迁移完成后，运行：
```bash
cd backend && go build ./...
```

确保没有编译错误。

## 示例：完整的迁移

**之前：**
```go
func (h *MeetingHandler) GetMeeting(c *gin.Context) {
    id, err := parseMeetingID(c)
    if err != nil {
        return
    }

    meeting, err := h.meetingService.GetMeetingByID(id)
    if err != nil {
        middleware.ErrorResponseJSON(c, http.StatusNotFound, "Meeting not found", err)
        return
    }

    middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{...})
}
```

**之后：**
```go
func (h *MeetingHandler) GetMeeting(c *gin.Context) {
    id, err := parseMeetingID(c)
    if err != nil {
        return
    }

    meeting, err := h.meetingService.GetMeetingByID(id)
    if err != nil {
        middleware.ErrorResponse(c, err)  // 自动映射到 ErrCodeMeetingNotFound
        return
    }

    middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{...})
}
```





