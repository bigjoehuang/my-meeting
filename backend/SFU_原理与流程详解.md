# WebRTC SFU 原理与流程详解

## 目录
1. [什么是 SFU](#什么是-sfu)
2. [SFU vs MCU vs P2P](#sfu-vs-mcu-vs-p2p)
3. [SFU 架构原理](#sfu-架构原理)
4. [完整工作流程](#完整工作流程)
5. [关键技术点](#关键技术点)
6. [代码实现说明](#代码实现说明)

---

## 什么是 SFU

**SFU (Selective Forwarding Unit)** 中文翻译为**选择性转发单元**，是一种 WebRTC 媒体服务器架构。

### 核心特点

1. **选择性转发**：SFU 不进行媒体流的混合或转码，而是直接将每个客户端的媒体流转发给其他所有客户端
2. **独立流**：每个客户端都会收到其他所有客户端的独立媒体流
3. **低延迟**：由于不进行转码，延迟较低
4. **可扩展**：适合多人视频会议场景

### 简单理解

想象一个会议室：
- **P2P 模式**：每个人直接和其他人说话（需要 N×(N-1) 个连接）
- **MCU 模式**：所有人对着一个中央混音器说话，混音器混合后发给每个人（服务器压力大）
- **SFU 模式**：所有人对着一个转发器说话，转发器把每个人的话原样转发给其他人（服务器只转发，不处理）

---

## SFU vs MCU vs P2P

### 对比表

| 特性 | P2P | MCU | SFU |
|------|-----|-----|-----|
| **连接数** | N×(N-1) | N | N |
| **服务器负载** | 无 | 高（需要转码） | 中（只转发） |
| **延迟** | 低 | 中 | 低 |
| **带宽** | 客户端高 | 服务器高 | 服务器中 |
| **可扩展性** | 差（连接数爆炸） | 中 | 好 |
| **实现复杂度** | 低 | 高 | 中 |

### 适用场景

- **P2P**：1对1视频通话
- **MCU**：需要录制、混音、转码的场景
- **SFU**：多人视频会议（本项目的选择）

---

## SFU 架构原理

### 架构图

```
客户端A ──┐
          │
客户端B ──┼──> SFU服务器 ──┐
          │                │
客户端C ──┘                │
                           │
        ┌──────────────────┼──────────────────┐
        │                  │                  │
    客户端A            客户端B            客户端C
    (接收B和C)        (接收A和C)        (接收A和B)
```

### 工作原理

1. **每个客户端连接到 SFU**
   - 客户端通过 WebSocket 连接到信令服务器
   - 信令服务器为每个客户端创建一个 Peer 连接

2. **客户端发送媒体流**
   - 客户端 A 发送音频/视频流到 SFU
   - SFU 接收流并存储

3. **SFU 转发媒体流**
   - SFU 将客户端 A 的流转发给客户端 B 和 C
   - SFU 将客户端 B 的流转发给客户端 A 和 C
   - SFU 将客户端 C 的流转发给客户端 A 和 B

4. **客户端接收媒体流**
   - 每个客户端收到其他所有客户端的独立流
   - 客户端可以独立控制每个流的显示（如画中画）

---

## 完整工作流程

### 阶段 1：连接建立

```
1. 客户端登录，获取 JWT token
   ↓
2. 客户端创建/加入会议，获取 meeting_id
   ↓
3. 客户端通过 WebSocket 连接到信令服务器
   ws://server/signaling/ws?token=xxx&meeting_id=xxx
   ↓
4. 信令服务器验证 token，创建 Client 对象
   ↓
5. 信令服务器将 Client 注册到 Hub（会议中心）
```

### 阶段 2：WebRTC 信令交换

```
客户端                                    SFU服务器
  │                                         │
  │  ──────── offer (SDP) ─────────────>   │
  │                                         │
  │                                         │ 1. 创建/获取房间
  │                                         │ 2. 创建 Peer 连接
  │                                         │ 3. 设置远程描述（offer）
  │                                         │ 4. 创建 answer
  │                                         │
  │  <────── answer (SDP) ──────────────   │
  │                                         │
  │  ──────── ICE candidate ──────────>   │
  │                                         │
  │  <────── ICE candidate ────────────   │
  │                                         │
  │  (重复交换 ICE candidates)              │
  │                                         │
  │  <─────── 连接建立完成 ─────────────   │
```

### 阶段 3：媒体流传输

```
客户端A                                    SFU                                   客户端B
  │                                         │                                       │
  │ ──────── 音频/视频流 ─────────────>    │                                       │
  │                                         │                                       │
  │                                         │ ──────── 转发 A 的流 ─────────────>   │
  │                                         │                                       │
  │                                         │ <──────── 音频/视频流 ──────────────   │
  │                                         │                                       │
  │ <──────── 转发 B 的流 ──────────────   │                                       │
```

### 详细步骤说明

#### 步骤 1：客户端发送 Offer

```javascript
// 客户端代码示例（JavaScript）
const pc = new RTCPeerConnection();
const stream = await navigator.mediaDevices.getUserMedia({video: true, audio: true});

// 添加本地流
stream.getTracks().forEach(track => {
    pc.addTrack(track, stream);
});

// 创建 offer
const offer = await pc.createOffer();
await pc.setLocalDescription(offer);

// 通过 WebSocket 发送 offer
ws.send(JSON.stringify({
    type: "offer",
    data: {
        sdp: offer.sdp,
        type: "offer"
    }
}));
```

#### 步骤 2：SFU 处理 Offer

```go
// 服务器端代码（Go）
func (c *Client) handleOffer(message *Message) {
    // 1. 获取或创建房间
    room := c.hub.GetSFU().GetOrCreateRoom(c.MeetingID)
    
    // 2. 创建 Peer 连接（如果不存在）
    if c.peer == nil {
        peer, _ := c.hub.GetSFU().CreatePeer(room, c.UserID)
        c.peer = peer
    }
    
    // 3. 设置远程描述（客户端的 offer）
    offer := webrtc.SessionDescription{
        Type: webrtc.SDPTypeOffer,
        SDP:  message.Data["sdp"].(string),
    }
    c.peer.SetRemoteDescription(offer)
    
    // 4. 创建 answer
    answer, _ := c.peer.CreateAnswer()
    
    // 5. 发送 answer 给客户端
    c.SendMessage(answerMsg)
}
```

#### 步骤 3：媒体流转发

```go
// 当 SFU 接收到客户端的媒体流时
func (r *Room) ForwardTrack(sourcePeerID string, track *webrtc.TrackRemote, ...) {
    // 1. 获取房间中的其他所有 Peer
    peersToForward := getOtherPeers(sourcePeerID)
    
    // 2. 为每个目标 Peer 创建本地轨道
    for _, peer := range peersToForward {
        localTrack := createLocalTrack(track)
        peer.AddTrack(localTrack)
        
        // 3. 在 goroutine 中转发 RTP 数据包
        go func() {
            for {
                data := track.Read()  // 从源读取
                localTrack.Write(data) // 写入目标
            }
        }()
    }
}
```

---

## 关键技术点

### 1. WebRTC 信令协议

**SDP (Session Description Protocol)**：描述媒体流信息的文本协议

```
v=0
o=- 1234567890 2 IN IP4 127.0.0.1
s=-
t=0 0
a=group:BUNDLE 0 1
m=audio 9 UDP/TLS/RTP/SAVPF 111
c=IN IP4 0.0.0.0
a=rtcp:9 IN IP4 0.0.0.0
a=ice-ufrag:test
a=ice-pwd:test
...
```

### 2. ICE (Interactive Connectivity Establishment)

用于 NAT 穿透和网络连接建立：

- **STUN**：发现公网 IP 和端口
- **TURN**：在无法直接连接时中继流量
- **ICE Candidate**：网络路径候选

### 3. RTP (Real-time Transport Protocol)

用于传输媒体流数据：

- **RTP 包**：包含音频/视频数据
- **RTCP 包**：包含统计和控制信息

### 4. 媒体流转发机制

```
源客户端 ──> SFU 接收轨道 ──> 创建多个本地轨道 ──> 转发给目标客户端
```

每个目标客户端都有独立的转发 goroutine，互不干扰。

---

## 代码实现说明

### 核心文件结构

```
backend/internal/
├── sfu/
│   ├── sfu.go      # SFU 服务器主文件（管理房间）
│   ├── room.go     # 房间管理（管理 Peer，转发媒体流）
│   └── peer.go     # Peer 连接（WebRTC 连接封装）
└── signaling/
    ├── hub.go      # WebSocket Hub（管理客户端连接）
    └── client.go   # 客户端处理（处理信令消息）
```

### 关键类和方法

#### 1. SFU 类

```go
type SFU struct {
    Rooms map[string]*Room  // 房间映射表
    mu    sync.RWMutex      // 并发安全锁
}

// 主要方法：
- GetOrCreateRoom()  // 获取或创建房间
- CreatePeer()       // 创建 Peer 连接
- RemovePeer()       // 移除 Peer 连接
```

#### 2. Room 类

```go
type Room struct {
    ID        string
    MeetingID string
    Peers     map[string]*Peer  // 房间中的所有 Peer
    config    webrtc.Configuration
}

// 主要方法：
- AddPeer()          // 添加 Peer 到房间
- RemovePeer()       // 从房间移除 Peer
- ForwardTrack()     // 转发媒体流（核心功能）
```

#### 3. Peer 类

```go
type Peer struct {
    ID        string
    UserID    int64
    PC        *webrtc.PeerConnection  // WebRTC 连接
}

// 主要方法：
- CreateAnswer()           // 创建 answer
- SetRemoteDescription()   // 设置远程描述
- AddICECandidate()        // 添加 ICE candidate
- AddTrack()              // 添加轨道（用于转发）
```

### 数据流示例

假设有 3 个客户端（A、B、C）加入会议：

```
1. 客户端 A 连接
   → Hub 创建 Client A
   → SFU 创建 Room
   → SFU 创建 Peer A
   → Room 添加 Peer A

2. 客户端 B 连接
   → Hub 创建 Client B
   → SFU 获取 Room（已存在）
   → SFU 创建 Peer B
   → Room 添加 Peer B

3. 客户端 A 发送媒体流
   → Peer A 的 OnTrack 回调触发
   → Room.ForwardTrack() 被调用
   → 为 Peer B 创建本地轨道
   → 启动 goroutine 转发 RTP 包
   → 客户端 B 收到客户端 A 的流

4. 客户端 B 发送媒体流
   → Peer B 的 OnTrack 回调触发
   → Room.ForwardTrack() 被调用
   → 为 Peer A 创建本地轨道
   → 启动 goroutine 转发 RTP 包
   → 客户端 A 收到客户端 B 的流
```

---

## 总结

### SFU 的优势

1. **低延迟**：不进行转码，直接转发
2. **可扩展**：适合多人会议
3. **灵活性**：客户端可以独立控制每个流
4. **资源效率**：服务器只转发，不处理

### 适用场景

- ✅ 多人视频会议
- ✅ 在线教育
- ✅ 远程协作
- ✅ 直播互动

### 注意事项

1. **带宽要求**：服务器需要足够的带宽（N 个客户端 = N 个上行 + N×(N-1) 个下行）
2. **NAT 穿透**：需要配置 STUN/TURN 服务器
3. **错误处理**：需要处理连接断开、网络错误等情况
4. **资源清理**：客户端断开时需要清理 Peer 连接

---

## 参考资源

- [WebRTC 官方文档](https://webrtc.org/)
- [Pion WebRTC 文档](https://pion.ly/)
- [SFU vs MCU 对比](https://webrtc.org/getting-started/video-chat-application-architecture/)

---

**文档版本**: 1.0  
**最后更新**: 2025-11-29

