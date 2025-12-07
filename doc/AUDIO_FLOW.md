# 音频采集、传输、播放完整流程说明

## 目录
1. [概述](#概述)
2. [音频采集（麦克风输入）](#音频采集麦克风输入)
3. [音频传输（WebRTC + SFU）](#音频传输webrtc--sfu)
4. [音频播放（扬声器输出）](#音频播放扬声器输出)
5. [完整流程图](#完整流程图)
6. [关键技术细节](#关键技术细节)
7. [代码实现位置](#代码实现位置)
8. [常见问题排查](#常见问题排查)

---

## 概述

本项目的音频系统采用 **WebRTC + SFU（选择性转发单元）** 架构，实现多人实时音频通信。整个流程分为三个阶段：

1. **音频采集**：从麦克风获取音频数据
2. **音频传输**：通过 WebRTC 和 SFU 服务器转发音频流
3. **音频播放**：将接收到的音频数据输出到扬声器

### 架构图

```
┌─────────────────────────────────────────────────────────────────┐
│                        客户端 A (Flutter)                        │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐     │
│  │   麦克风     │───▶│  WebRTC      │───▶│  扬声器      │     │
│  │  (采集)      │    │  (传输)      │    │  (播放)      │     │
│  └──────────────┘    └──────┬───────┘    └──────────────┘     │
│                              │                                   │
│                              │ WebRTC 连接                       │
│                              ▼                                   │
└──────────────────────────────┼───────────────────────────────────┘
                               │
                    ┌──────────┴──────────┐
                    │                     │
                    ▼                     ▼
            ┌──────────────┐      ┌──────────────┐
            │  SFU 服务器  │      │  SFU 服务器  │
            │  (Go)        │      │  (Go)        │
            └──────┬───────┘      └──────┬───────┘
                   │                     │
                   │ 转发音频流           │ 转发音频流
                   │                     │
┌──────────────────┴─────────────────────┴──────────────────────┐
│                        客户端 B (Flutter)                      │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐     │
│  │   麦克风     │───▶│  WebRTC      │───▶│  扬声器      │     │
│  │  (采集)      │    │  (传输)      │    │  (播放)      │     │
│  └──────────────┘    └──────┬───────┘    └──────────────┘     │
│                              │                                   │
│                              │ WebRTC 连接                       │
│                              ▼                                   │
└─────────────────────────────────────────────────────────────────┘
```

---

## 音频采集（麦克风输入）

### 1. 流程概述

音频采集发生在客户端（Flutter），使用 `flutter_webrtc` 包访问系统麦克风。

### 2. 详细步骤

#### 步骤 1：请求麦克风权限

**代码位置**: `frontend/lib/services/webrtc_service.dart`

```dart
// 获取用户媒体（只获取音频，不获取视频）
Future<void> _getUserMedia() async {
  // 定义音频约束
  Map<String, dynamic> constraints;
  
  // Mac 平台使用简化约束
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    constraints = <String, dynamic>{
      'audio': true,  // 使用简单的音频约束
      'video': false,
    };
  } else {
    // 其他平台使用详细约束（包含音频处理选项）
    constraints = <String, dynamic>{
      'audio': {
        'echoCancellation': true,    // 回声消除
        'noiseSuppression': true,    // 噪声抑制
        'autoGainControl': true,     // 自动增益控制
      },
      'video': false,
    };
  }
  
  // 调用系统 API 获取媒体流
  _localStream = await navigator.mediaDevices.getUserMedia(constraints);
}
```

**关键点**：
- **Mac 平台**：使用简化约束（`audio: true`），兼容性更好
- **其他平台**：使用详细约束，启用音频处理（回声消除、噪声抑制、自动增益控制）
- 如果权限被拒绝或设备不可用，会抛出异常

#### 步骤 2：获取音频轨道

```dart
// 检查音频轨道
final audioTracks = _localStream!.getAudioTracks();

if (audioTracks.isEmpty) {
  throw Exception('获取的音频流中没有音频轨道');
}

// 检查每个音频轨道的状态
for (var track in audioTracks) {
  // 轨道ID、标签、启用状态、静音状态
  AppLogger.audio('音频轨道详情 - 轨道ID: ${track.id}, 标签: ${track.label}, 已启用: ${track.enabled}, 静音: ${track.muted}');
}
```

**关键点**：
- 每个媒体流可以包含多个音频轨道（通常只有一个）
- 需要检查轨道是否已启用（`enabled`）和是否静音（`muted`）

#### 步骤 3：将音频轨道添加到 PeerConnection

```dart
// 将本地流添加到 PeerConnection
_localStream!.getTracks().forEach((track) {
  _peerConnection!.addTrack(track, _localStream!);
  
  if (track.kind == 'audio') {
    AppLogger.audio('添加音频轨道到PeerConnection - 轨道ID: ${track.id}');
  }
});
```

**关键点**：
- 将音频轨道添加到 WebRTC PeerConnection
- 这样音频数据就可以通过 WebRTC 连接发送

### 3. 音频数据格式

- **采样率**：通常为 48kHz（由系统决定）
- **声道**：单声道（mono）
- **编码格式**：PCM（未压缩）→ WebRTC 内部编码为 Opus
- **数据流**：实时流，以 RTP 数据包形式传输

### 4. 错误处理

常见错误及处理：

| 错误类型 | 原因 | 处理方式 |
|---------|------|---------|
| `NotFoundError` | 未找到麦克风设备 | 提示用户检查设备连接和系统设置 |
| `NotAllowedError` | 权限被拒绝 | 提示用户在系统设置中授权 |
| `NotReadableError` | 设备被其他应用占用 | 提示用户关闭其他使用麦克风的应用 |
| `OverconstrainedError` | 音频约束无法满足 | 提示用户检查设备是否支持所需格式 |

---

## 音频传输（WebRTC + SFU）

### 1. 流程概述

音频传输分为两个阶段：
1. **信令阶段**：通过 WebSocket 交换 SDP 和 ICE candidates，建立 WebRTC 连接
2. **媒体传输阶段**：通过 WebRTC 连接传输 RTP 音频数据包，SFU 服务器转发给其他客户端

### 2. 信令阶段（建立连接）

#### 步骤 1：创建 Offer

**代码位置**: `frontend/lib/services/webrtc_service.dart`

```dart
// 创建并发送 offer
Future<void> createOffer() async {
  // 创建 offer SDP
  final offer = await _peerConnection!.createOffer();
  
  // 检查 SDP 中是否包含音频媒体部分
  final sdp = offer.sdp ?? '';
  final hasAudio = sdp.contains('m=audio');
  
  if (!hasAudio) {
    AppLogger.error('⚠️ 警告：创建的 offer 中没有音频媒体部分！');
  }
  
  // 设置本地描述
  await _peerConnection!.setLocalDescription(offer);
  
  // 通过 WebSocket 发送 offer 给服务器
  _signalingService.sendOffer(sdp, offer.type ?? 'offer');
}
```

**关键点**：
- Offer SDP 包含音频媒体描述（`m=audio`）
- SDP 描述了音频编解码器、传输协议等信息
- 通过 WebSocket 发送给服务器

#### 步骤 2：服务器处理 Offer

**代码位置**: `backend/internal/signaling/message_handler.go`

```go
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
        // 当客户端开始发送音频流时，会触发此回调
        peer.SetOnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
            room.ForwardTrack(c.peer.ID, track, receiver)
        })
    }
    
    // 4. 设置远程描述（客户端的 offer）
    offer := webrtc.SessionDescription{
        Type: webrtc.SDPTypeOffer,
        SDP:  message.Data["sdp"].(string),
    }
    c.peer.SetRemoteDescription(offer)
    
    // 5. 创建 answer
    answer, err := c.peer.CreateAnswer()
    
    // 6. 优化 SDP（优先使用 Opus 编解码器）
    optimizedSDP := sfu.OptimizeSDP(answer.SDP)
    answer.SDP = optimizedSDP
    
    // 7. 发送 answer 给客户端
    c.SendMessage(answerMsg)
}
```

**关键点**：
- 服务器为每个客户端创建一个 Peer 连接
- 设置 `OnTrack` 回调，用于接收客户端发送的音频流
- 创建 Answer SDP 并优化（优先使用 Opus 编解码器）

#### 步骤 3：交换 ICE Candidates

**代码位置**: 
- 客户端: `frontend/lib/services/webrtc_service.dart`
- 服务器: `backend/internal/signaling/message_handler.go`

```dart
// 客户端监听 ICE candidate
_peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
  if (candidate.candidate != null) {
    // 通过 WebSocket 发送给服务器
    _signalingService.sendCandidate(
      candidate.candidate!,
      candidate.sdpMLineIndex ?? 0,
      candidate.sdpMid ?? '',
    );
  }
};
```

```go
// 服务器处理 ICE candidate
func (c *Client) handleCandidate(message *Message) {
    candidate := webrtc.ICECandidateInit{
        Candidate:     message.Data["candidate"].(string),
        SDPMid:        message.Data["sdpMid"].(string),
        SDPMLineIndex: message.Data["sdpMLineIndex"].(int),
    }
    c.peer.AddICECandidate(candidate)
}
```

**关键点**：
- ICE candidates 用于建立网络连接（NAT 穿透）
- 客户端和服务器都会生成多个 candidates（不同网络路径）
- WebRTC 自动选择最佳路径建立连接

### 3. 媒体传输阶段（音频数据转发）

#### 步骤 1：客户端发送音频流

当 WebRTC 连接建立后，客户端开始发送音频数据：

```
麦克风 → 音频轨道 → PeerConnection → RTP 数据包 → 网络 → SFU 服务器
```

**数据格式**：
- **协议**：RTP (Real-time Transport Protocol)
- **编码**：Opus（WebRTC 自动编码）
- **数据包大小**：通常 20ms 的音频数据（约 40-60 字节）
- **传输频率**：每 20ms 一个数据包（50 个包/秒）

#### 步骤 2：SFU 接收音频流

**代码位置**: `backend/internal/sfu/peer.go`

```go
// Peer 的 OnTrack 回调（当接收到客户端发送的音频流时触发）
pc.OnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
    if track.Kind() == webrtc.RTPCodecTypeAudio {
        log.Printf("🎤 [Peer OnTrack] 收到音频轨道 - Peer ID: %s, 用户ID: %d, 轨道ID: %s", 
            peer.ID, peer.UserID, track.ID())
    }
    
    // 调用设置的回调函数（转发给房间中的其他 Peer）
    if peer.onTrack != nil {
        peer.onTrack(track, receiver)
    }
})
```

**关键点**：
- 当客户端开始发送音频流时，`OnTrack` 回调被触发
- 回调函数会调用 `Room.ForwardTrack()` 转发音频流

#### 步骤 3：SFU 转发音频流（核心功能）

**代码位置**: `backend/internal/sfu/room.go`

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
    
    // 2. 为每个目标 Peer 创建本地轨道并转发
    for _, peer := range peersToForward {
        // 创建本地轨道，使用相同的编解码器
        codec := track.Codec()
        localTrack, err := webrtc.NewTrackLocalStaticRTP(
            codec.RTPCodecCapability, // 使用相同的编解码器（Opus）
            track.ID(),               // 使用相同的轨道 ID
            track.StreamID(),         // 使用相同的流 ID
        )
        
        // 将本地轨道添加到目标 Peer 的连接中
        sender, err := peer.AddTrack(localTrack)
        
        // 3. 在单独的 goroutine 中转发 RTP 数据包
        go func(peer *Peer, localTrack *webrtc.TrackLocalStaticRTP) {
            buf := make([]byte, 1500) // RTP 数据包缓冲区（最大 1500 字节）
            
            for {
                // 从源轨道读取 RTP 数据包
                n, _, err := track.Read(buf)
                if err != nil {
                    log.Printf("❌ 读取音频数据包失败: %v", err)
                    break
                }
                
                // 将 RTP 数据包写入目标 Peer 的本地轨道
                // 这样数据包就会被发送到目标客户端
                if _, err := localTrack.Write(buf[:n]); err != nil {
                    log.Printf("❌ 写入音频数据包失败: %v", err)
                    break
                }
            }
        }(peer, localTrack, sender)
    }
}
```

**关键点**：
- **选择性转发**：SFU 不进行转码，直接转发 RTP 数据包（零拷贝）
- **并发转发**：每个目标 Peer 都有独立的 goroutine 转发数据，互不干扰
- **编解码器一致**：使用相同的编解码器（Opus），无需转码
- **录制支持**：如果房间正在录制，音频流会同时发送到录制器

#### 步骤 4：客户端接收音频流

**代码位置**: `frontend/lib/services/webrtc_service.dart`

```dart
// 监听远程流
_peerConnection!.onTrack = (RTCTrackEvent event) {
  if (event.streams.isNotEmpty) {
    final stream = event.streams[0];
    final track = event.track;
    
    // 检查是否是音频轨道
    if (track.kind == 'audio') {
      AppLogger.audio('📥 [音频接收] 收到远程音频流 - 流ID: ${stream.id}, 轨道ID: ${track.id}');
      
      // 获取音频轨道
      final audioTracks = stream.getAudioTracks();
      
      // 确保音频轨道已启用
      for (var audioTrack in audioTracks) {
        if (!audioTrack.enabled) {
          audioTrack.enabled = true;
        }
        
        // 检查播放条件
        if (audioTrack.enabled && audioTrack.muted != true) {
          AppLogger.success('✅ [音频播放] 音频轨道已就绪，应该正在播放');
        }
      }
    }
    
    // 添加到远程流列表
    if (!_remoteStreams.contains(stream)) {
      _remoteStreams.add(stream);
      _remoteStreamController.add(List.from(_remoteStreams));
    }
  }
};
```

**关键点**：
- 当收到远程音频流时，`onTrack` 回调被触发
- 音频轨道会自动播放（通过 WebRTC 内部机制）
- 需要确保轨道已启用（`enabled = true`）

### 4. 音频编解码

#### 编解码器选择

**代码位置**: `backend/internal/sfu/sdp_optimizer.go`

项目优先使用 **Opus** 编解码器：

- **优势**：
  - 低延迟（20-60ms）
  - 高音质（支持 6-510 kbps）
  - 自适应比特率
  - 回声消除和噪声抑制支持

- **备选编解码器**：
  - G.711 μ-law (PCMU)
  - G.711 A-law (PCMA)

#### 音频参数

- **采样率**：48kHz（WebRTC 标准）
- **声道**：单声道（mono）
- **比特率**：32-64 kbps（自适应）
- **帧大小**：20ms（每帧包含 20ms 的音频数据）

---

## 音频播放（扬声器输出）

### 1. 流程概述

音频播放由 WebRTC 自动处理，当收到远程音频流时，会自动输出到系统扬声器。

### 2. 详细步骤

#### 步骤 1：接收远程音频流

当 SFU 转发音频流到客户端时，WebRTC 会自动接收：

```dart
// onTrack 回调被触发
_peerConnection!.onTrack = (RTCTrackEvent event) {
  final stream = event.streams[0];
  final track = event.track;
  
  if (track.kind == 'audio') {
    // 音频轨道已自动添加到流中
    // WebRTC 会自动播放
  }
};
```

#### 步骤 2：音频轨道自动播放

**关键点**：
- WebRTC 会自动将音频轨道输出到系统音频设备（扬声器）
- 不需要手动调用播放 API
- 只要轨道已启用（`enabled = true`）且未静音（`muted != true`），就会自动播放

#### 步骤 3：音频数据处理流程

```
RTP 数据包 → WebRTC 解码器 → PCM 音频数据 → 系统音频输出 → 扬声器
```

**数据转换**：
1. **RTP 数据包**：从网络接收的 Opus 编码数据
2. **解码**：WebRTC 自动解码为 PCM 音频数据
3. **系统音频输出**：通过系统音频 API 输出到扬声器

### 3. 音频播放控制

#### 静音/取消静音

```dart
// 切换静音（本地音频）
Future<void> toggleMute() async {
  final audioTracks = _localStream!.getAudioTracks();
  if (audioTracks.isNotEmpty) {
    final audioTrack = audioTracks.first;
    audioTrack.enabled = !audioTrack.enabled;
    
    // 发送静音状态给服务器
    _signalingService.sendMuteStatus(!audioTrack.enabled);
  }
}
```

#### 音量控制

音量控制由系统处理，WebRTC 不直接控制音量。可以通过系统音量设置调整。

---

## 完整流程图

### 时序图

```
客户端 A                     SFU 服务器                    客户端 B
    │                            │                            │
    │──1. 获取麦克风权限─────────>│                            │
    │                            │                            │
    │──2. 创建 Offer─────────────>│                            │
    │                            │──3. 创建 Peer A────────────│
    │                            │──4. 创建 Answer────────────>│
    │                            │                            │
    │<──5. 收到 Answer───────────│                            │
    │                            │                            │
    │──6. 交换 ICE Candidates───>│<──7. 交换 ICE Candidates───│
    │                            │                            │
    │<──8. WebRTC 连接建立───────│──9. WebRTC 连接建立───────>│
    │                            │                            │
    │──10. 发送音频流───────────>│                            │
    │                            │──11. 接收音频流────────────│
    │                            │──12. 转发给 Peer B────────>│
    │                            │                            │
    │                            │<──13. 发送音频流───────────│
    │                            │──14. 接收音频流────────────│
    │<──15. 转发给 Peer A────────│                            │
    │                            │                            │
    │──16. 播放音频───────────────│                            │
    │                            │                            │
```

### 数据流图

```
┌─────────────────────────────────────────────────────────────────┐
│                        客户端 A                                  │
│                                                                  │
│  麦克风                                                          │
│    │                                                             │
│    ▼                                                             │
│  PCM 音频数据                                                    │
│    │                                                             │
│    ▼                                                             │
│  WebRTC 编码 (Opus)                                             │
│    │                                                             │
│    ▼                                                             │
│  RTP 数据包                                                      │
│    │                                                             │
│    ▼                                                             │
└────┼────────────────────────────────────────────────────────────┘
     │
     │ WebRTC 连接
     │
     ▼
┌─────────────────────────────────────────────────────────────────┐
│                        SFU 服务器                                │
│                                                                  │
│  接收 RTP 数据包                                                 │
│    │                                                             │
│    ▼                                                             │
│  读取数据包 (track.Read)                                         │
│    │                                                             │
│    ▼                                                             │
│  转发给 Peer B (localTrack.Write)                               │
│    │                                                             │
│    ▼                                                             │
│  转发给 Peer C (localTrack.Write)                               │
│    │                                                             │
└────┼────────────────────────────────────────────────────────────┘
     │
     │ WebRTC 连接
     │
     ▼
┌─────────────────────────────────────────────────────────────────┐
│                        客户端 B                                  │
│                                                                  │
│  接收 RTP 数据包                                                 │
│    │                                                             │
│    ▼                                                             │
│  WebRTC 解码 (Opus → PCM)                                       │
│    │                                                             │
│    ▼                                                             │
│  PCM 音频数据                                                    │
│    │                                                             │
│    ▼                                                             │
│  系统音频输出                                                    │
│    │                                                             │
│    ▼                                                             │
│  扬声器                                                          │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 关键技术细节

### 1. RTP 数据包格式

RTP (Real-time Transport Protocol) 数据包结构：

```
┌─────────────────────────────────────────────────────────────┐
│ RTP Header (12 bytes)                                        │
│  - Version (2 bits)                                           │
│  - Padding (1 bit)                                            │
│  - Extension (1 bit)                                           │
│  - CSRC Count (4 bits)                                        │
│  - Marker (1 bit)                                             │
│  - Payload Type (7 bits) - 标识编解码器（Opus = 111）         │
│  - Sequence Number (16 bits)                                   │
│  - Timestamp (32 bits)                                        │
│  - SSRC (32 bits)                                             │
├─────────────────────────────────────────────────────────────┤
│ RTP Payload (音频数据)                                        │
│  - Opus 编码的音频数据（20ms 的音频）                         │
│  - 大小：约 40-60 字节                                        │
└─────────────────────────────────────────────────────────────┘
```

### 2. 音频数据包大小

- **帧大小**：20ms（每帧包含 20ms 的音频数据）
- **采样率**：48kHz
- **每帧样本数**：48,000 × 0.02 = 960 个样本
- **PCM 数据大小**：960 × 2 字节（16-bit） = 1,920 字节
- **Opus 编码后**：约 40-60 字节（压缩比约 32:1）
- **RTP 包总大小**：约 52-72 字节（包含 RTP 头部）

### 3. 传输频率

- **数据包频率**：50 个包/秒（每 20ms 一个包）
- **比特率**：约 32-64 kbps（自适应）
- **带宽需求**：每个音频流约 40-80 kbps（包含 RTP 头部和网络开销）

### 4. 延迟分析

| 阶段 | 延迟 | 说明 |
|------|------|------|
| 音频采集 | 0-10ms | 麦克风硬件延迟 |
| 编码 | 20ms | Opus 编码延迟（20ms 帧） |
| 网络传输 | 10-100ms | 取决于网络质量 |
| SFU 转发 | <1ms | 直接转发，几乎无延迟 |
| 解码 | 20ms | Opus 解码延迟（20ms 帧） |
| 音频输出 | 0-10ms | 系统音频输出延迟 |
| **总延迟** | **50-150ms** | 端到端延迟 |

### 5. 音频质量优化

#### 回声消除（AEC）

- **位置**：客户端采集时（`echoCancellation: true`）
- **作用**：消除扬声器输出被麦克风采集的回声
- **实现**：WebRTC 自动处理

#### 噪声抑制（NS）

- **位置**：客户端采集时（`noiseSuppression: true`）
- **作用**：抑制背景噪声
- **实现**：WebRTC 自动处理

#### 自动增益控制（AGC）

- **位置**：客户端采集时（`autoGainControl: true`）
- **作用**：自动调整音量，保持一致的音量水平
- **实现**：WebRTC 自动处理

---

## 代码实现位置

### 客户端（Flutter）

| 功能 | 文件 | 关键方法 |
|------|------|---------|
| 音频采集 | `frontend/lib/services/webrtc_service.dart` | `_getUserMedia()` |
| 创建 Offer | `frontend/lib/services/webrtc_service.dart` | `createOffer()` |
| 处理 Answer | `frontend/lib/services/webrtc_service.dart` | `_handleAnswer()` |
| 处理 ICE Candidate | `frontend/lib/services/webrtc_service.dart` | `_handleCandidate()` |
| 接收远程流 | `frontend/lib/services/webrtc_service.dart` | `onTrack` 回调 |
| 静音控制 | `frontend/lib/services/webrtc_service.dart` | `toggleMute()` |
| 信令服务 | `frontend/lib/services/signaling_service.dart` | `sendOffer()`, `sendCandidate()` |

### 服务器（Go）

| 功能 | 文件 | 关键方法 |
|------|------|---------|
| 处理 Offer | `backend/internal/signaling/message_handler.go` | `handleOffer()` |
| 处理 Answer | `backend/internal/signaling/message_handler.go` | `handleAnswer()` |
| 处理 ICE Candidate | `backend/internal/signaling/message_handler.go` | `handleCandidate()` |
| 创建 Peer | `backend/internal/sfu/sfu.go` | `CreatePeer()` |
| 转发音频流 | `backend/internal/sfu/room.go` | `ForwardTrack()` |
| 接收音频流 | `backend/internal/sfu/peer.go` | `OnTrack` 回调 |
| SDP 优化 | `backend/internal/sfu/sdp_optimizer.go` | `OptimizeSDP()` |

---

## 常见问题排查

### 1. 无法采集音频

**症状**：麦克风无法获取音频流

**排查步骤**：
1. 检查麦克风权限是否已授予
2. 检查麦克风设备是否已连接
3. 检查其他应用是否占用麦克风
4. 查看客户端日志：`AppLogger.audio()` 输出

**常见错误**：
- `NotFoundError`：未找到麦克风设备
- `NotAllowedError`：权限被拒绝
- `NotReadableError`：设备被占用

### 1.5. 纯音频连接问题（重要）

**症状**：音频无法传输或播放，但麦克风权限正常

**原因**：
- WebRTC 的 `bundlePolicy: 'max-bundle'` 策略期望有多个媒体流（音频+视频）
- 纯音频连接时，`max-bundle` 策略可能导致连接建立失败或音频无法传输

**解决方案**：
- 使用 `bundlePolicy: 'balanced'` 策略（已修复）
- `balanced` 策略兼容纯音频连接，也支持音频+视频连接

**代码位置**：`frontend/lib/services/webrtc_service.dart`

```dart
// 修复前（可能导致纯音频连接问题）
'bundlePolicy': 'max-bundle', // ❌ 期望有多个媒体流

// 修复后（支持纯音频连接）
'bundlePolicy': 'balanced', // ✅ 兼容纯音频和音视频连接
```

### 2. 音频无法传输

**症状**：本地有音频流，但其他客户端收不到

**排查步骤**：
1. 检查 WebRTC 连接是否建立（查看 ICE 连接状态）
2. 检查 Offer SDP 是否包含音频媒体部分（`m=audio`）
3. 检查音频轨道是否已添加到 PeerConnection
4. 查看服务器日志：`🎤 [音频转发]` 相关日志

**常见原因**：
- WebRTC 连接未建立（ICE 连接失败）
- Offer SDP 中没有音频媒体部分
- 音频轨道未添加到 PeerConnection

### 3. 音频无法播放

**症状**：收到远程音频流，但听不到声音

**排查步骤**：
1. 检查音频轨道是否已启用（`enabled = true`）
2. 检查音频轨道是否被静音（`muted != true`）
3. 检查系统音量设置
4. 检查扬声器设备是否正常工作
5. 查看客户端日志：`📥 [音频接收]` 和 `✅ [音频播放]` 相关日志

**常见原因**：
- 音频轨道未启用
- 音频轨道被静音
- 系统音量设置为 0
- 扬声器设备故障

### 4. 音频延迟过高

**症状**：音频延迟明显（>200ms）

**排查步骤**：
1. 检查网络延迟（ping 服务器）
2. 检查网络带宽是否充足
3. 检查是否有网络丢包
4. 查看服务器日志：连接质量监控日志

**优化建议**：
- 使用更近的服务器（减少网络延迟）
- 配置 TURN 服务器（优化 NAT 穿透）
- 检查网络带宽（确保足够带宽）

### 5. 音频质量差

**症状**：音频有杂音、断断续续

**排查步骤**：
1. 检查网络丢包率
2. 检查网络带宽是否充足
3. 检查编解码器配置（是否使用 Opus）
4. 查看服务器日志：连接质量监控日志

**优化建议**：
- 启用音频处理（回声消除、噪声抑制、自动增益控制）
- 使用 Opus 编解码器（更好的音质）
- 优化网络连接（减少丢包）

### 6. 多人会议音频问题

**症状**：多人会议时音频混乱或丢失

**排查步骤**：
1. 检查 SFU 转发逻辑（`ForwardTrack`）
2. 检查房间中的 Peer 数量
3. 检查服务器资源（CPU、内存、带宽）
4. 查看服务器日志：`🎤 [音频转发]` 相关日志

**常见原因**：
- SFU 转发失败（某个 Peer 转发失败）
- 服务器资源不足（带宽、CPU）
- 房间中 Peer 数量过多

---

## 总结

本项目的音频系统采用 **WebRTC + SFU** 架构，实现了低延迟、高质量的多人实时音频通信。整个流程包括：

1. **音频采集**：从麦克风获取音频数据，启用音频处理（回声消除、噪声抑制、自动增益控制）
2. **音频传输**：通过 WebRTC 连接传输 RTP 数据包，SFU 服务器选择性转发给其他客户端
3. **音频播放**：WebRTC 自动解码并输出到系统扬声器

**关键优势**：
- ✅ 低延迟（50-150ms 端到端延迟）
- ✅ 高质量（Opus 编解码器，自适应比特率）
- ✅ 可扩展（SFU 架构，支持多人会议）
- ✅ 自动优化（回声消除、噪声抑制、自动增益控制）

**注意事项**：
- 需要配置 STUN/TURN 服务器（用于 NAT 穿透）
- 服务器需要足够的带宽（N 个客户端 = N 个上行流 + N×(N-1) 个下行流）
- 需要处理网络错误和连接断开情况

---

**文档版本**: 1.0  
**最后更新**: 2025-01-XX  
**基于项目**: my-meeting (Go + Flutter)

