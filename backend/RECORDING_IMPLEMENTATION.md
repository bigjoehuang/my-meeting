# 会议录制功能实现总结

## 概述

已实现完整的会议录制功能，只有主持人可以开始/停止录制。录制功能会捕获会议中所有参与者的音频流并保存到本地文件系统。

## 已完成的功能

### 1. 录制管理器 ✅

创建了 `internal/recording/manager.go` 和 `internal/recording/recorder.go`：
- **Recorder**: 管理单个会议的录制，支持多轨道录制
- **Manager**: 管理所有活动的录制会话
- 支持并发录制多个会议
- 自动创建存储目录

### 2. SFU 集成 ✅

更新了 `internal/sfu/room.go`：
- 在 `Room` 结构体中添加了 `recorder` 字段
- 在 `ForwardTrack` 方法中，如果正在录制，自动将音频轨道添加到录制器
- 只录制音频轨道（`webrtc.RTPCodecTypeAudio`）

### 3. 服务层 ✅

更新了 `internal/service/chat_service.go`：
- `StartRecording(meetingID, userID)`: 开始录制（仅主持人）
- `StopRecording(meetingID, userID)`: 停止录制（仅主持人）
- `GetRecordingStatus(meetingID)`: 查询录制状态
- 权限检查：验证用户是否为会议主持人
- 自动将录制信息保存到数据库

### 4. API 端点 ✅

在 `internal/handler/chat_handler.go` 中添加了：
- `POST /api/v1/meetings/:id/recordings/start` - 开始录制（需要认证，仅主持人）
- `POST /api/v1/meetings/:id/recordings/stop` - 停止录制（需要认证，仅主持人）
- `GET /api/v1/meetings/:id/recordings/status` - 查询录制状态（需要认证）

### 5. 配置 ✅

- 在 `config/config.go` 中添加了 `RecordingConfig`
- 在 `config/backend/config.yaml` 中添加了录制存储路径配置
- 默认存储路径：`./recordings`

### 6. 文件存储 ✅

- 录制文件存储在本地文件系统
- 文件命名格式：`meeting_{meetingUUID}_{timestamp}.raw`
- 文件包含时间戳和轨道信息
- 录制停止后自动保存到数据库

## API 使用示例

### 1. 开始录制

```bash
POST /api/v1/meetings/{meetingID}/recordings/start
Authorization: Bearer {token}

Response:
{
  "code": "00000",
  "message": "Recording started successfully",
  "data": {
    "meeting_id": 1,
    "status": "recording"
  }
}
```

### 2. 停止录制

```bash
POST /api/v1/meetings/{meetingID}/recordings/stop
Authorization: Bearer {token}

Response:
{
  "code": "00000",
  "message": "Recording stopped successfully",
  "data": {
    "id": 1,
    "meeting_id": 1,
    "file_url": "./recordings/meeting_xxx_20240101_120000.raw",
    "file_size": 1024000,
    "duration": 300,
    "created_at": "2024-01-01T12:00:00Z",
    "created_by": 1,
    "is_available": true
  }
}
```

### 3. 查询录制状态

```bash
GET /api/v1/meetings/{meetingID}/recordings/status
Authorization: Bearer {token}

Response:
{
  "code": "00000",
  "message": "success",
  "data": {
    "meeting_id": 1,
    "is_recording": true
  }
}
```

## 权限控制

- **开始录制**: 只有会议主持人可以调用
- **停止录制**: 只有会议主持人可以调用
- **查询状态**: 任何认证用户都可以查询
- **查看录制列表**: 任何认证用户都可以查看

## 录制文件格式

录制文件使用自定义格式：
- 每个RTP数据包前有头部信息：`T:{timestamp} K:{track_key} L:{length}\n`
- 头部后跟RTP数据包内容
- 支持多轨道同时录制

## 技术实现细节

### 1. 录制流程

1. 主持人调用 `StartRecording` API
2. 服务层验证权限（是否为主持人）
3. 创建 `Recorder` 实例
4. 将 `Recorder` 设置到 SFU Room
5. 当参与者发送音频流时，SFU 自动将轨道添加到录制器
6. 录制器将 RTP 数据包写入文件
7. 主持人调用 `StopRecording` API
8. 停止录制，保存文件信息到数据库

### 2. 并发安全

- 使用 `sync.RWMutex` 保护录制状态
- 每个轨道在独立的 goroutine 中录制
- 支持多会议同时录制

### 3. 错误处理

- 录制失败时自动清理资源
- 会议结束时自动停止录制（可选）
- 文件写入错误时记录日志

## 配置说明

在 `config/backend/config.yaml` 中配置：

```yaml
recording:
  storage_path: ./recordings  # 录制文件存储路径（相对或绝对路径）
```

环境变量支持：
```bash
MEETING_RECORDING_STORAGE_PATH=/path/to/recordings
```

## 后续改进建议

1. **文件格式优化**
   - 使用标准音频格式（如 WAV、MP3）
   - 支持视频录制
   - 添加转码功能

2. **存储优化**
   - 集成 MinIO 对象存储
   - 支持云存储（S3、OSS等）
   - 自动清理过期录制文件

3. **功能增强**
   - 录制质量设置（采样率、码率）
   - 选择性录制（只录制特定参与者）
   - 录制预览和回放

4. **性能优化**
   - 异步文件写入
   - 压缩录制文件
   - 分片存储大文件

## 相关文件

- `internal/recording/recorder.go` - 录制器实现
- `internal/recording/manager.go` - 录制管理器
- `internal/service/chat_service.go` - 录制服务
- `internal/handler/chat_handler.go` - 录制API处理器
- `internal/sfu/room.go` - SFU房间（集成录制）
- `config/backend/config.yaml` - 配置文件

## 测试建议

1. **功能测试**
   - 测试主持人开始/停止录制
   - 测试非主持人尝试录制（应返回错误）
   - 测试多会议同时录制
   - 测试录制文件生成

2. **性能测试**
   - 测试大量参与者同时录制
   - 测试长时间录制
   - 测试并发录制多个会议

3. **错误处理测试**
   - 测试存储路径不存在
   - 测试磁盘空间不足
   - 测试会议结束时录制状态





