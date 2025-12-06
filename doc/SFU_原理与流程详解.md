# WebRTC SFU 原理与流程详解

## 目录
1. [什么是 SFU](#什么是-sfu)
2. [SFU vs MCU vs P2P](#sfu-vs-mcu-vs-p2p)
3. [SFU 架构原理](#sfu-架构原理)
   - [项目架构层次](#项目架构层次)
   - [核心组件说明](#核心组件说明)
4. [完整工作流程](#完整工作流程)
   - [阶段 1：连接建立](#阶段-1连接建立)
   - [阶段 2：WebRTC 信令交换](#阶段-2webrtc-信令交换)
   - [阶段 3：媒体流传输](#阶段-3媒体流传输)
5. [关键技术点](#关键技术点)
   - [WebRTC 信令协议](#1-webrtc-信令协议)
   - [ICE 配置](#2-ice-interactive-connectivity-establishment)
   - [RTP 协议](#3-rtp-realtime-transport-protocol)
   - [媒体流转发机制](#4-媒体流转发机制)
   - [音频质量优化](#5-音频质量优化)
   - [连接质量监控](#6-连接质量监控)
   - [录制功能](#7-录制功能)
   - [屏幕共享支持](#8-屏幕共享支持)
6. [代码实现说明](#代码实现说明)
   - [核心文件结构](#核心文件结构)
   - [关键类和方法](#关键类和方法)
   - [数据流示例](#数据流示例)
7. [项目特定实现细节](#项目特定实现细节)
8. [总结](#总结)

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

### 项目架构层次

本项目采用分层架构，从外到内分为：

```
┌─────────────────────────────────────────────────────────┐
│                   客户端层 (Flutter)                      │
│  - WebSocket 连接（信令）                                 │
│  - WebRTC PeerConnection（媒体流）                        │
└────────────────────┬────────────────────────────────────┘
                     │
┌────────────────────▼────────────────────────────────────┐
│             信令层 (signaling/)                          │
│  ┌──────────────┐         ┌──────────────┐              │
│  │    Hub       │────────▶│   Client     │              │
│  │  (会议中心)   │         │  (客户端连接)  │              │
│  └──────────────┘         └──────────────┘              │
│         │                                                │
│         └──────────────┐                                 │
│                        ▼                                 │
│              ┌──────────────────┐                         │
│              │  SFU (媒体服务器) │                         │
│              └──────────────────┘                         │
└────────────────────┬────────────────────────────────────┘
                     │
┌────────────────────▼────────────────────────────────────┐
│             媒体层 (sfu/)                                 │
│  ┌──────────────┐         ┌──────────────┐              │
│  │     Room     │────────▶│     Peer     │              │
│  │   (房间管理)  │         │  (WebRTC连接) │              │
│  └──────────────┘         └──────────────┘              │
│         │                                                │
│         └──────────▶ 媒体流转发 (ForwardTrack)          │
└─────────────────────────────────────────────────────────┘
```

### 核心组件说明

#### 1. Hub（信令中心）
- **位置**: `backend/internal/signaling/hub.go`
- **职责**: 
  - 管理所有 WebSocket 客户端连接
  - 按会议 ID 组织客户端（`meetings map[string]map[*Client]bool`）
  - 广播消息给会议中的其他客户端
  - 持有 SFU 实例，作为信令层和媒体层的桥梁

#### 2. Client（客户端连接）
- **位置**: `backend/internal/signaling/client.go`
- **职责**:
  - 维护单个客户端的 WebSocket 连接
  - 处理信令消息（offer、answer、candidate、chat 等）
  - 管理用户状态（静音、视频、屏幕共享）
  - 持有对应的 Peer 连接引用

#### 3. SFU（媒体服务器）
- **位置**: `backend/internal/sfu/sfu.go`
- **职责**:
  - 管理所有房间（`Rooms map[string]*Room`）
  - 创建和销毁房间
  - 创建和移除 Peer 连接

#### 4. Room（房间）
- **位置**: `backend/internal/sfu/room.go`
- **职责**:
  - 管理一个会议中的所有 Peer（参与者）
  - **核心功能**: 转发媒体流（`ForwardTrack`）
  - 配置 WebRTC（STUN/TURN 服务器）
  - 支持录制功能

#### 5. Peer（WebRTC 连接）
- **位置**: `backend/internal/sfu/peer.go`
- **职责**:
  - 封装 WebRTC PeerConnection
  - 处理 WebRTC 信令（offer、answer、ICE candidate）
  - 接收和发送媒体流
  - 监控连接质量

### 架构图

```
客户端A ──┐
          │ WebSocket (信令)
客户端B ──┼──> Hub ──> Client A ──> SFU ──> Room ──> Peer A
          │                                    │
客户端C ──┘                                    ├──> Peer B
                                                └──> Peer C
                                                      │
        ┌─────────────────────────────────────────────┼─────────────┐
        │                                             │             │
    客户端A (WebRTC)                             客户端B (WebRTC)  客户端C (WebRTC)
    (接收B和C的流)                                (接收A和C的流)  (接收A和B的流)
```

### 工作原理

1. **信令连接建立**
   - 客户端通过 WebSocket 连接到 `ws://server/signaling/ws?token=xxx&meeting_id=xxx`
   - Hub 验证 token，创建 Client 对象
   - Client 注册到 Hub 的对应会议中

2. **WebRTC 连接建立**
   - 客户端发送 offer，Client 处理信令
   - SFU 获取或创建 Room（每个会议一个房间）
   - SFU 创建 Peer 连接（每个客户端一个 Peer）
   - 完成 SDP 和 ICE candidate 交换

3. **媒体流接收和转发**
   - 客户端发送媒体流到 Peer
   - Peer 的 `OnTrack` 回调触发
   - Room 的 `ForwardTrack` 方法被调用
   - 为房间中的其他每个 Peer 创建本地轨道
   - 启动 goroutine 转发 RTP 数据包

4. **客户端接收媒体流**
   - 每个客户端通过自己的 Peer 接收其他客户端的独立流
   - 客户端可以独立控制每个流的显示（如画中画、静音）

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
  │     (通过 WebSocket)                    │
  │                                         │ 1. Client.handleOffer()
  │                                         │ 2. SFU.GetOrCreateRoom()
  │                                         │ 3. SFU.CreatePeer()
  │                                         │ 4. Peer.SetRemoteDescription()
  │                                         │ 5. Peer.CreateAnswer()
  │                                         │ 6. SDP 优化（音频编解码器）
  │                                         │
  │  <────── answer (SDP) ──────────────   │
  │     (通过 WebSocket)                    │
  │                                         │
  │  ──────── ICE candidate ──────────>   │
  │     (通过 WebSocket)                    │
  │                                         │ Peer.AddICECandidate()
  │                                         │
  │  <────── ICE candidate ────────────   │
  │     (通过 WebSocket)                    │
  │     (Peer.OnICECandidate 回调)          │
  │                                         │
  │  (重复交换 ICE candidates)              │
  │                                         │
  │  <─────── 连接建立完成 ─────────────   │
  │     (ICEConnectionState = Connected)    │
  │                                         │ 启动质量监控
```

#### 详细信令流程

**步骤 1: 客户端发送 Offer**

```dart
// Flutter 客户端代码（实际项目代码）
final offer = await _peerConnection!.createOffer();
await _peerConnection!.setLocalDescription(offer);

// 通过 WebSocket 发送 offer
_signalingService.sendOffer(
  offer.sdp!,
  offer.type.toString(),
);
```

**步骤 2: 服务器处理 Offer**

```go
// 服务器端代码（backend/internal/signaling/message_handler.go）
func (c *Client) handleOffer(message *Message) {
    // 1. 获取或创建房间（每个会议一个房间）
    room := c.hub.GetSFU().GetOrCreateRoom(c.MeetingID)
    
    // 2. 创建 Peer 连接（如果不存在）
    if c.peer == nil {
        peer, err := c.hub.GetSFU().CreatePeer(room, c.UserID)
        if err != nil {
            log.Printf("Error creating peer: %v", err)
            return
        }
        c.peer = peer
        
        // 3. 设置媒体流接收回调
        // 当客户端开始发送音频/视频流时，会触发此回调
        peer.SetOnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
            room.ForwardTrack(c.peer.ID, track, receiver)
        })
        
        // 4. 设置 ICE candidate 回调
        peer.SetOnICE(func(candidate *webrtc.ICECandidate) {
            if candidate != nil {
                // 发送 ICE candidate 给客户端
                candidateMsg := &Message{
                    Type: "candidate",
                    Data: map[string]interface{}{
                        "candidate": candidate.ToJSON().Candidate,
                    },
                }
                c.SendMessage(candidateMsg)
            }
        })
    }
    
    // 5. 设置远程描述（客户端的 offer）
    offer := webrtc.SessionDescription{
        Type: webrtc.SDPTypeOffer,
        SDP:  message.Data["sdp"].(string),
    }
    c.peer.SetRemoteDescription(offer)
    
    // 6. 创建 answer
    answer, err := c.peer.CreateAnswer()
    
    // 7. 优化 SDP（优先使用 Opus 编解码器）
    optimizedSDP := sfu.OptimizeSDP(answer.SDP)
    answer.SDP = optimizedSDP
    
    // 8. 发送 answer 给客户端
    c.SendMessage(answerMsg)
}
```

**步骤 3: ICE Candidate 交换**

- 客户端和服务器都会生成多个 ICE candidates（不同网络路径）
- 通过 WebSocket 交换 candidates
- WebRTC 自动选择最佳路径建立连接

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

#### 步骤 3：媒体流转发（核心实现）

这是 SFU 的核心功能，实际代码位于 `backend/internal/sfu/room.go`：

```go
// ForwardTrack 将来自一个 Peer 的媒体流转发给房间中的其他所有 Peer
func (r *Room) ForwardTrack(sourcePeerID string, track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
    // 1. 获取需要转发到的所有其他 Peer（不包括发送者自己）
    r.mu.RLock()
    peersToForward := make([]*Peer, 0)
    for peerID, peer := range r.Peers {
        if peerID != sourcePeerID {
            peersToForward = append(peersToForward, peer)
        }
    }
    r.mu.RUnlock()
    
    // 2. 检查是否有录制器，如果有则添加到录制器
    if r.recorder != nil && r.recorder.IsActive() && track.Kind() == webrtc.RTPCodecTypeAudio {
        sourcePeer, _ := r.GetPeer(sourcePeerID)
        r.recorder.AddTrack(sourcePeerID, sourcePeer.UserID, track)
    }
    
    // 3. 为每个目标 Peer 创建本地轨道并转发
    for _, peer := range peersToForward {
        // 创建本地轨道，使用相同的编解码器和轨道 ID
        localTrack, err := webrtc.NewTrackLocalStaticRTP(
            track.Codec().RTPCodecCapability, // 使用相同的编解码器
            track.ID(),                        // 使用相同的轨道 ID
            track.StreamID(),                  // 使用相同的流 ID
        )
        if err != nil {
            log.Printf("Error creating local track: %v", err)
            continue
        }
        
        // 将本地轨道添加到目标 Peer 的连接中
        sender, err := peer.AddTrack(localTrack)
        if err != nil {
            log.Printf("Error adding track to peer: %v", err)
            continue
        }
        
        // 4. 在单独的 goroutine 中转发 RTP 数据包
        // 这样可以并发处理多个转发任务，不会阻塞
        go func(peer *Peer, localTrack *webrtc.TrackLocalStaticRTP, sender *webrtc.RTPSender) {
            buf := make([]byte, 1500) // RTP 数据包缓冲区（最大 1500 字节）
            for {
                // 从源轨道读取 RTP 数据包
                n, _, err := track.Read(buf)
                if err != nil {
                    log.Printf("Error reading track: %v", err)
                    break
                }
                
                // 将 RTP 数据包写入目标 Peer 的本地轨道
                if _, err := localTrack.Write(buf[:n]); err != nil {
                    log.Printf("Error writing to local track: %v", err)
                    break
                }
            }
        }(peer, localTrack, sender)
    }
}
```

**关键点说明**：

1. **并发转发**: 每个目标 Peer 都有独立的 goroutine 转发数据，互不干扰
2. **零拷贝转发**: 直接转发 RTP 数据包，不进行解码/编码
3. **录制支持**: 如果房间正在录制，音频流会同时发送到录制器
4. **屏幕共享检测**: 代码会检测是否为屏幕共享流（通过 stream ID）
5. **错误处理**: 如果某个 Peer 转发失败，不影响其他 Peer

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

#### 项目中的 ICE 配置

**配置文件位置**: `config/backend/config.yaml`

```yaml
webrtc:
  stun_servers:
    - stun:stun.l.google.com:19302  # Google 公共 STUN 服务器
  turn_servers: []  # TURN 服务器（生产环境需要配置）
  ice:
    ice_candidate_policy: all  # "all", "relay", "none"
    ice_receiving_timeout: 30   # ICE 接收超时（秒）
    ice_restart_timeout: 10     # ICE 重启超时（秒）
    enable_monitoring: true     # 启用连接状态监控
```

**代码实现**: `backend/internal/sfu/room.go`

```go
// 创建房间时配置 ICE 服务器
func NewRoom(id string, meetingID string) *Room {
    cfg := config.GetConfig()
    iceServers := []webrtc.ICEServer{}
    
    // 添加 STUN 服务器
    for _, stun := range cfg.WebRTC.STUNServers {
        iceServers = append(iceServers, webrtc.ICEServer{
            URLs: []string{stun},
        })
    }
    
    // 添加 TURN 服务器
    for _, turn := range cfg.WebRTC.TURNServers {
        iceServers = append(iceServers, webrtc.ICEServer{
            URLs: []string{turn},
        })
    }
    
    // 如果配置了 "relay" 策略，只使用 TURN 服务器
    if cfg.WebRTC.ICE.ICECandidatePolicy == "relay" {
        // 只使用 TURN 服务器（更安全，但需要更多带宽）
    }
}
```

**ICE 连接状态监控**:

```go
// 监控 ICE 连接状态（backend/internal/signaling/message_handler.go）
peer.SetOnICEState(func(state webrtc.ICEConnectionState) {
    switch state {
    case webrtc.ICEConnectionStateConnected:
        // 连接成功，启动质量监控
        monitor := sfu.NewQualityMonitor(peer.ID, peer.PC)
        monitor.Start(5 * time.Second)
    case webrtc.ICEConnectionStateFailed:
        // 连接失败，记录错误
        log.Printf("ICE connection failed")
    }
})
```

### 3. RTP (Real-time Transport Protocol)

用于传输媒体流数据：

- **RTP 包**：包含音频/视频数据
- **RTCP 包**：包含统计和控制信息

### 4. 媒体流转发机制

```
源客户端 ──> SFU 接收轨道 ──> 创建多个本地轨道 ──> 转发给目标客户端
```

每个目标客户端都有独立的转发 goroutine，互不干扰。

### 5. 音频质量优化

项目实现了音频质量优化，包括：

**SDP 优化**: `backend/internal/sfu/sdp_optimizer.go`

- 优先使用 Opus 编解码器（更好的音质和压缩比）
- 配置音频参数（采样率、比特率、回声消除等）

**配置示例**:

```yaml
webrtc:
  media:
    audio:
      codec_priority:
        - opus    # 优先使用 Opus
        - pcmu    # 备选：G.711 μ-law
        - pcma    # 备选：G.711 A-law
      sample_rate: 48000        # 采样率 48kHz
      bitrate: 64000             # 比特率 64kbps
      echo_cancellation: true    # 回声消除
      noise_suppression: true    # 噪声抑制
      auto_gain_control: true   # 自动增益控制
      channels: 1                # 单声道
```

### 6. 连接质量监控

项目实现了连接质量监控和自适应码率：

**质量监控器**: `backend/internal/sfu/quality_monitor.go`

```go
// 监控连接质量
monitor := sfu.NewQualityMonitor(peer.ID, peer.PC)
monitor.SetOnQualityChange(func(quality *sfu.ConnectionQuality) {
    // 根据质量调整码率（自适应）
    adjustBitrateBasedOnQuality(peer, quality, cfg)
    
    // 发送信号强度给客户端
    signalMsg := &Message{
        Type: "signal_strength",
        Data: map[string]interface{}{
            "signal_strength": quality.SignalStrength,
        },
    }
    client.SendMessage(signalMsg)
})
monitor.Start(5 * time.Second) // 每5秒监控一次
```

**监控指标**:
- 信号强度
- 丢包率
- 延迟
- 带宽使用情况

### 7. 录制功能

项目支持会议录制：

```go
// 房间可以设置录制器
room.SetRecorder(recorder)

// 转发媒体流时，同时发送到录制器
if r.recorder != nil && r.recorder.IsActive() && track.Kind() == webrtc.RTPCodecTypeAudio {
    r.recorder.AddTrack(sourcePeerID, sourcePeer.UserID, track)
}
```

**录制配置**:

```yaml
recording:
  storage_path: ./recordings  # 录制文件存储路径
```

### 8. 屏幕共享支持

项目支持屏幕共享功能：

```go
// 检测屏幕共享流
isScreenShare := track.StreamID() == "screen" || 
                 strings.HasPrefix(track.StreamID(), "screen")

if isScreenShare {
    log.Printf("Forwarding screen share track from peer %s", sourcePeerID)
}
```

屏幕共享流会像普通视频流一样被转发给其他参与者。

---

## 代码实现说明

### 核心文件结构

```
backend/internal/
├── sfu/
│   ├── sfu.go           # SFU 服务器主文件（管理房间）
│   ├── room.go          # 房间管理（管理 Peer，转发媒体流）
│   ├── peer.go          # Peer 连接（WebRTC 连接封装）
│   ├── quality_monitor.go  # 连接质量监控
│   └── sdp_optimizer.go    # SDP 优化（音频编解码器）
└── signaling/
    ├── hub.go           # WebSocket Hub（管理客户端连接）
    ├── client.go        # 客户端处理（WebSocket 连接管理）
    └── message_handler.go  # 信令消息处理（offer、answer、candidate 等）
```

### 关键类和方法

#### 1. SFU 类

**文件**: `backend/internal/sfu/sfu.go`

```go
type SFU struct {
    Rooms map[string]*Room  // 房间映射表，key 是房间 ID
    mu    sync.RWMutex      // 读写锁，保证并发安全
}

// 主要方法：
- GetOrCreateRoom(meetingID string) *Room  // 获取或创建房间（通过会议 ID）
- GetRoom(meetingID string) (*Room, bool)  // 获取房间
- RemoveRoom(meetingID string)             // 移除房间（会关闭所有 Peer）
- CreatePeer(room *Room, userID int64) (*Peer, error)  // 创建 Peer 连接
- RemovePeer(meetingID string, peerID string)           // 移除 Peer 连接
```

**关键实现**:
- 房间通过会议 ID 查找（不是房间 ID）
- 房间为空时自动删除
- 所有操作都是线程安全的

#### 2. Room 类

**文件**: `backend/internal/sfu/room.go`

```go
type Room struct {
    ID        string                  // 房间的唯一标识符（UUID）
    MeetingID string                  // 对应的会议 ID（UUID）
    Peers     map[string]*Peer        // 房间中的所有 Peer，key 是 Peer ID
    mu        sync.RWMutex            // 读写锁，保证并发安全
    config    webrtc.Configuration    // WebRTC 配置（包含 STUN/TURN 服务器）
    recorder  *recording.Recorder     // 录制器（如果正在录制）
}

// 主要方法：
- AddPeer(peer *Peer)                    // 添加 Peer 到房间，设置 OnTrack 回调
- RemovePeer(peerID string)               // 从房间移除 Peer，关闭连接
- GetPeer(peerID string) (*Peer, bool)    // 获取指定 Peer
- GetPeers() []*Peer                      // 获取所有 Peer
- ForwardTrack(sourcePeerID, track, receiver)  // 转发媒体流（核心功能）
- SetRecorder(rec *recording.Recorder)   // 设置录制器
- Close()                                 // 关闭房间，清理所有 Peer
```

**关键实现**:
- 创建房间时从配置读取 STUN/TURN 服务器
- 添加 Peer 时自动设置 `OnTrack` 回调，用于接收媒体流
- `ForwardTrack` 是核心方法，实现媒体流转发
- 支持录制功能（只录制音频流）

#### 3. Peer 类

**文件**: `backend/internal/sfu/peer.go`

```go
type Peer struct {
    ID          string                          // Peer 的唯一标识符（UUID）
    UserID      int64                           // 对应的用户 ID
    MeetingID   string                          // 所属的会议 ID
    PC          *webrtc.PeerConnection          // WebRTC 对等连接对象
    AudioTrack  *webrtc.TrackLocalStaticRTP     // 音频轨道（用于发送）
    VideoTrack  *webrtc.TrackLocalStaticRTP     // 视频轨道（用于发送）
    mu          sync.RWMutex                   // 读写锁
    onTrack     func(*webrtc.TrackRemote, *webrtc.RTPReceiver)  // 接收媒体流回调
    onICE       func(*webrtc.ICECandidate)      // ICE candidate 回调
    onICEState  func(webrtc.ICEConnectionState) // ICE 连接状态回调
    qualityMonitor *QualityMonitor              // 连接质量监控器
}

// 主要方法：
- CreateAnswer() (*webrtc.SessionDescription, error)  // 创建 answer
- SetRemoteDescription(desc webrtc.SessionDescription) error  // 设置远程描述
- AddICECandidate(candidate webrtc.ICECandidateInit) error  // 添加 ICE candidate
- AddTrack(track *webrtc.TrackLocalStaticRTP) (*webrtc.RTPSender, error)  // 添加轨道
- SetOnTrack(callback)  // 设置接收媒体流回调
- SetOnICE(callback)    // 设置 ICE candidate 回调
- SetOnICEState(callback)  // 设置 ICE 连接状态回调
- GetQualityMonitor() *QualityMonitor  // 获取质量监控器
- Close() error  // 关闭 Peer 连接
```

**关键实现**:
- 创建 Peer 时设置 WebRTC 事件处理器（OnTrack、OnICECandidate 等）
- 支持质量监控和自适应码率
- 线程安全的所有操作

### 数据流示例

假设有 3 个客户端（A、B、C）加入会议：

```
1. 客户端 A 连接
   → WebSocket 连接: ws://server/signaling/ws?token=xxx&meeting_id=xxx
   → Hub.registerClient() 创建 Client A
   → Hub 将 Client A 添加到 meetings[meetingID]
   → 客户端 A 发送 offer
   → Client.handleOffer() 处理
   → SFU.GetOrCreateRoom() 创建 Room（如果不存在）
   → SFU.CreatePeer() 创建 Peer A
   → Room.AddPeer() 添加 Peer A，设置 OnTrack 回调
   → Peer.SetRemoteDescription() 设置 offer
   → Peer.CreateAnswer() 创建 answer
   → 发送 answer 给客户端 A
   → 交换 ICE candidates
   → WebRTC 连接建立完成

2. 客户端 B 连接
   → Hub 创建 Client B
   → SFU.GetOrCreateRoom() 获取已存在的 Room
   → SFU.CreatePeer() 创建 Peer B
   → Room.AddPeer() 添加 Peer B
   → WebRTC 连接建立完成

3. 客户端 A 发送媒体流
   → Peer A 的 PC.OnTrack 回调触发
   → Room.ForwardTrack(peerA.ID, track, receiver) 被调用
   → 获取房间中的其他 Peer（Peer B）
   → 为 Peer B 创建本地轨道（NewTrackLocalStaticRTP）
   → Peer B.AddTrack() 添加轨道
   → 启动 goroutine 转发 RTP 包：
      - 从 track.Read() 读取数据包
      - 写入 localTrack.Write()
   → 客户端 B 收到客户端 A 的流

4. 客户端 B 发送媒体流
   → Peer B 的 OnTrack 回调触发
   → Room.ForwardTrack(peerB.ID, track, receiver) 被调用
   → 获取房间中的其他 Peer（Peer A）
   → 为 Peer A 创建本地轨道
   → 启动 goroutine 转发 RTP 包
   → 客户端 A 收到客户端 B 的流

5. 客户端 C 连接
   → 类似客户端 B 的流程
   → 现在房间中有 3 个 Peer

6. 客户端 A 发送媒体流（3 人会议）
   → Room.ForwardTrack() 被调用
   → 获取其他 Peer（Peer B 和 Peer C）
   → 为 Peer B 和 Peer C 分别创建本地轨道
   → 启动 2 个 goroutine 并发转发
   → 客户端 B 和 C 都收到客户端 A 的流
```

**并发转发示例**:

```
客户端 A 发送流
    │
    ├─> goroutine 1: 转发给 Peer B
    │   └─> 客户端 B 接收
    │
    └─> goroutine 2: 转发给 Peer C
        └─> 客户端 C 接收
```

每个转发任务都是独立的 goroutine，互不阻塞。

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

1. **带宽要求**：服务器需要足够的带宽
   - N 个客户端 = N 个上行流 + N×(N-1) 个下行流
   - 例如：10 人会议 = 10 个上行 + 90 个下行 = 100 个流
   - 每个音频流约 64 kbps，视频流约 500-2000 kbps

2. **NAT 穿透**：需要配置 STUN/TURN 服务器
   - 开发环境：可以使用 Google 公共 STUN 服务器
   - 生产环境：**必须配置自己的 TURN 服务器**（用于复杂网络环境）
   - TURN 服务器配置示例：
     ```yaml
     turn_servers:
       - turn:turn.example.com:3478?transport=udp
       - turn:turn.example.com:3478?transport=tcp
     ```

3. **错误处理**：需要处理连接断开、网络错误等情况
   - 客户端断开时，`Client.readPump()` 的 defer 会清理 Peer 连接
   - 房间为空时自动删除房间
   - 转发失败时不影响其他 Peer

4. **资源清理**：客户端断开时需要清理 Peer 连接
   ```go
   // Client.readPump() 的 defer 函数
   defer func() {
       if c.peer != nil {
           c.hub.GetSFU().RemovePeer(c.MeetingID, c.peer.ID)
           c.peer.Close()
       }
       c.hub.unregister <- c
       c.conn.Close()
   }()
   ```

5. **并发安全**：所有共享数据结构都使用锁保护
   - SFU.Rooms: `sync.RWMutex`
   - Room.Peers: `sync.RWMutex`
   - Peer 操作: `sync.RWMutex`

6. **性能优化**：
   - 使用 goroutine 并发转发媒体流
   - SDP 优化（优先使用 Opus 编解码器）
   - 连接质量监控和自适应码率

7. **录制功能**：
   - 只录制音频流（不录制视频和屏幕共享）
   - 录制文件存储在配置的 `storage_path` 目录
   - 需要手动启动和停止录制

8. **屏幕共享**：
   - 通过检测 stream ID 判断是否为屏幕共享
   - 屏幕共享流会像普通视频流一样被转发
   - 客户端需要单独创建屏幕共享轨道

---

## 参考资源

- [WebRTC 官方文档](https://webrtc.org/)
- [Pion WebRTC 文档](https://pion.ly/)
- [SFU vs MCU 对比](https://webrtc.org/getting-started/video-chat-application-architecture/)

---

## 项目特定实现细节

### WebSocket 信令协议

项目使用 WebSocket 进行信令传输，消息格式：

```json
{
  "type": "offer|answer|candidate|chat|mute|video|...",
  "from": "user_id",
  "to": "target_user_id",  // 可选
  "meeting_id": "meeting_uuid",
  "data": {
    "sdp": "...",           // 用于 offer/answer
    "candidate": "...",    // 用于 candidate
    "content": "...",      // 用于 chat
    "muted": true,         // 用于 mute
    "video_on": false     // 用于 video
  }
}
```

### 信令消息类型

| 消息类型 | 方向 | 说明 |
|---------|------|------|
| `offer` | 客户端 → 服务器 | WebRTC offer（SDP） |
| `answer` | 服务器 → 客户端 | WebRTC answer（SDP） |
| `candidate` | 双向 | ICE candidate |
| `connected` | 服务器 → 客户端 | WebSocket 连接成功 |
| `join` | 服务器 → 客户端 | 用户加入会议 |
| `leave` | 服务器 → 客户端 | 用户离开会议 |
| `chat` | 双向 | 聊天消息 |
| `mute` | 双向 | 静音状态变化 |
| `video` | 双向 | 视频状态变化 |
| `screen_share_start` | 双向 | 开始屏幕共享 |
| `screen_share_stop` | 双向 | 停止屏幕共享 |
| `signal_strength` | 服务器 → 客户端 | 信号强度 |

### 配置环境变量

项目支持通过环境变量覆盖配置：

```bash
# 服务器配置
MEETING_SERVER_PORT=8080
MEETING_SERVER_MODE=release

# WebRTC 配置
MEETING_WEBRTC_STUN_SERVERS=stun:stun.example.com:3478
MEETING_WEBRTC_TURN_SERVERS=turn:turn.example.com:3478

# 数据库配置
MEETING_DATABASE_HOST=localhost
MEETING_DATABASE_PORT=3306
MEETING_DATABASE_USER=root
MEETING_DATABASE_PASSWORD=password
MEETING_DATABASE_DBNAME=meeting

# JWT 配置
MEETING_JWT_SECRET=your_secret_key
MEETING_JWT_EXPIRE=86400
```

### 调试和监控

1. **日志级别**: 在配置文件中设置 `log.level`（debug/info/warn/error）
2. **连接状态监控**: 启用 `webrtc.ice.enable_monitoring` 查看 ICE 连接状态
3. **质量监控**: 连接建立后自动启动质量监控，每 5 秒报告一次

### 常见问题排查

1. **连接失败**:
   - 检查 STUN/TURN 服务器配置
   - 检查防火墙和 NAT 设置
   - 查看 ICE 连接状态日志

2. **媒体流不转发**:
   - 检查 Peer 是否正确添加到 Room
   - 检查 OnTrack 回调是否设置
   - 查看 ForwardTrack 日志

3. **音质问题**:
   - 检查 SDP 优化是否启用
   - 检查编解码器配置（优先使用 Opus）
   - 检查音频参数（采样率、比特率）

---

**文档版本**: 2.0  
**最后更新**: 2025-01-XX  
**基于项目**: my-meeting (Go + Flutter)

