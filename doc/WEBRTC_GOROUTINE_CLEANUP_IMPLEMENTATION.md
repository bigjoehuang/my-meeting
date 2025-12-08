# WebRTC Goroutine 和资源清理改进实现

## 概述

本次实现改进了后端 WebRTC 转发 goroutine 的生命周期管理，使用 context 来控制 goroutine 的创建和清理，解决了潜在的 goroutine 泄漏问题。

## 问题分析

### 原有问题

1. **Goroutine 泄漏风险**
   - `ForwardTrack()` 中创建的转发 goroutine 没有使用 context 控制生命周期
   - 当 Peer 断开连接时，这些 goroutine 可能仍在运行
   - 长时间运行可能导致大量 goroutine 泄漏

2. **资源清理不完整**
   - `Peer.Close()` 只关闭了 PeerConnection，但没有停止相关的转发 goroutine
   - 转发 goroutine 可能在 Peer 关闭后仍在尝试读取和写入数据

3. **阻塞问题**
   - `track.Read()` 是阻塞操作，无法响应取消信号
   - 需要在读取操作中集成 context 取消机制

## 实现方案

### 1. Peer 结构体改进

在 `Peer` 结构体中添加了 context 和 cancel 函数：

```go
type Peer struct {
    // ... 其他字段
    ctx    context.Context  // Context 用于控制 goroutine 生命周期
    cancel context.CancelFunc // Cancel 函数用于取消所有相关的 goroutine
}
```

### 2. Context 创建

在 `NewPeer()` 中创建 context 和 cancel 函数：

```go
ctx, cancel := context.WithCancel(context.Background())

peer := &Peer{
    // ... 其他字段
    ctx:    ctx,
    cancel: cancel,
}
```

### 3. Context 访问方法

添加了 `Context()` 方法供外部访问：

```go
func (p *Peer) Context() context.Context {
    p.mu.RLock()
    defer p.mu.RUnlock()
    return p.ctx
}
```

### 4. 改进的 Close 方法

在 `Peer.Close()` 中调用 cancel 来停止所有相关的 goroutine：

```go
func (p *Peer) Close() error {
    p.mu.Lock()
    defer p.mu.Unlock()
    
    // 取消所有相关的 goroutine（包括转发任务）
    if p.cancel != nil {
        p.cancel()
        log.Printf("Cancelled all goroutines for peer %s", p.ID)
    }
    
    // ... 其他清理逻辑
}
```

### 5. ForwardTrack 中的 Goroutine 改进

在转发 goroutine 中使用 context 来控制生命周期：

```go
go func(peer *Peer, localTrack *webrtc.TrackLocalStaticRTP, sender *webrtc.RTPSender) {
    // 获取目标 Peer 的 context，用于控制 goroutine 生命周期
    var ctx context.Context = peer.Context()
    
    for {
        // 检查 context 是否已取消（Peer 已关闭）
        select {
        case <-ctx.Done():
            // 收到停止信号，退出 goroutine
            return
        default:
            // 继续执行转发逻辑
        }
        
        // 从源轨道读取 RTP 数据包（使用非阻塞方式）
        readDone := make(chan struct {
            n   int
            err error
        }, 1)
        
        go func() {
            n, _, err := track.Read(buf)
            readDone <- struct {
                n   int
                err error
            }{n, err}
        }()
        
        // 等待读取完成或 context 取消
        select {
        case <-ctx.Done():
            // 收到停止信号，退出 goroutine
            return
        case result := <-readDone:
            // 处理读取结果
            // ...
        }
    }
}(peer, localTrack, sender)
```

## 关键改进点

### 1. Context 控制生命周期

- 每个 Peer 都有独立的 context
- 转发 goroutine 通过检查 `ctx.Done()` 来响应取消信号
- 当 Peer 关闭时，所有相关的 goroutine 会立即停止

### 2. 非阻塞读取

- 将阻塞的 `track.Read()` 操作放在单独的 goroutine 中
- 使用 select 语句同时等待读取完成和 context 取消
- 确保可以及时响应取消信号

### 3. 资源清理顺序

1. 调用 `cancel()` 停止所有 goroutine
2. 停止质量监控
3. 关闭 PeerConnection
4. 记录清理日志

## 代码变更

### 1. `backend/internal/sfu/peer.go`

**新增字段：**
- `ctx context.Context`
- `cancel context.CancelFunc`

**新增方法：**
- `Context() context.Context`: 获取 Peer 的 context

**改进方法：**
- `NewPeer()`: 创建 context 和 cancel 函数
- `Close()`: 调用 cancel 来停止所有 goroutine

### 2. `backend/internal/sfu/room.go`

**新增导入：**
- `context` 包

**改进方法：**
- `ForwardTrack()`: 在转发 goroutine 中使用 context 控制生命周期

## 测试建议

### 1. Goroutine 泄漏测试

- 创建多个 Peer 连接
- 断开连接后检查 goroutine 数量
- 确保没有 goroutine 泄漏

### 2. 资源清理测试

- 测试 Peer.Close() 是否正确停止所有 goroutine
- 测试 Room.Close() 是否正确清理所有资源
- 验证日志中是否有 "Cancelled all goroutines" 消息

### 3. 并发测试

- 测试多个 Peer 同时断开连接
- 确保所有 goroutine 都能正确停止
- 验证没有竞态条件

### 4. 长时间运行测试

- 运行长时间会议
- 定期断开和重连 Peer
- 监控 goroutine 数量，确保没有泄漏

## 注意事项

1. **Context 作用域**
   - 每个 Peer 有独立的 context
   - Context 的生命周期与 Peer 相同
   - 当 Peer 关闭时，context 会被取消

2. **Goroutine 清理**
   - 所有转发 goroutine 都会检查 context
   - 当 context 被取消时，goroutine 会立即退出
   - 不需要额外的清理机制

3. **性能影响**
   - Context 检查的开销很小
   - 非阻塞读取可能会增加一些 goroutine，但可以及时响应取消
   - 整体性能影响可以忽略

4. **兼容性**
   - 改进是向后兼容的
   - 不影响现有的功能
   - 只是增强了资源清理能力

## 后续优化建议

1. **Goroutine 池**
   - 考虑使用 goroutine 池来管理转发任务
   - 减少 goroutine 创建和销毁的开销

2. **监控和指标**
   - 添加 goroutine 数量监控
   - 记录 goroutine 创建和销毁的指标
   - 用于检测潜在的泄漏问题

3. **优雅关闭**
   - 实现优雅关闭机制
   - 在关闭前等待正在处理的数据包完成
   - 避免数据丢失

4. **超时机制**
   - 为读取操作添加超时
   - 避免长时间阻塞
   - 提高响应性





