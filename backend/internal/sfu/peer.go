package sfu

import (
	"context"
	"log"
	"sync"

	"github.com/pion/webrtc/v3"
)

// Peer 表示一个 WebRTC 对等连接
// 每个 Peer 对应一个客户端连接，用于在 SFU 和客户端之间传输媒体流
// 
// 在 SFU 架构中：
// - SFU 为每个客户端创建一个 Peer 连接
// - 客户端发送媒体流到 SFU 的 Peer
// - SFU 将接收到的媒体流转发给其他 Peer
// - 每个客户端通过自己的 Peer 接收其他客户端的媒体流
type Peer struct {
	ID          string                          // Peer 的唯一标识符
	UserID      int64                           // 对应的用户 ID
	MeetingID   string                       // 所属的会议 ID
	PC          *webrtc.PeerConnection          // WebRTC 对等连接对象
	AudioTrack  *webrtc.TrackLocalStaticRTP     // 音频轨道（用于发送音频到客户端）
	VideoTrack  *webrtc.TrackLocalStaticRTP     // 视频轨道（用于发送视频到客户端）
	mu          sync.RWMutex                   // 读写锁，保证并发安全
	ctx         context.Context                 // Context 用于控制 goroutine 生命周期
	cancel      context.CancelFunc              // Cancel 函数用于取消所有相关的 goroutine
	onTrack     func(*webrtc.TrackRemote, *webrtc.RTPReceiver) // 接收到媒体流时的回调
	onICE       func(*webrtc.ICECandidate)      // ICE candidate 生成时的回调
	onICEState  func(webrtc.ICEConnectionState) // ICE 连接状态变化时的回调
	onDataChannel func(*webrtc.DataChannel)    // 数据通道创建时的回调
	qualityMonitor *QualityMonitor              // 连接质量监控器
}

// NewPeer 创建一个新的 Peer 连接
// 
// 参数：
//   - id: Peer 的唯一标识符
//   - userID: 对应的用户 ID
//   - meetingID: 所属的会议 ID
//   - config: WebRTC 配置（包含 STUN/TURN 服务器）
//
// 返回创建的 Peer 对象和可能的错误
func NewPeer(id string, userID int64, meetingID string, config webrtc.Configuration) (*Peer, error) {
	// 创建 WebRTC 对等连接
	// 这个连接用于与客户端进行媒体流传输
	pc, err := webrtc.NewPeerConnection(config)
	if err != nil {
		return nil, err
	}

	// 创建 context 和 cancel 函数，用于控制 goroutine 生命周期
	ctx, cancel := context.WithCancel(context.Background())
	
	peer := &Peer{
		ID:        id,
		UserID:    userID,
		MeetingID: meetingID,
		PC:        pc,
		ctx:       ctx,
		cancel:    cancel,
	}

	// 设置事件处理器
	
	// OnTrack: 当接收到来自客户端的媒体流时触发
	// 这个回调会在客户端开始发送音频/视频时被调用
	pc.OnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
		// 记录所有轨道接收情况（包括音频和视频）
		trackKind := "unknown"
		if track.Kind() == webrtc.RTPCodecTypeAudio {
			trackKind = "audio"
			log.Printf("🎤 [Peer OnTrack] 收到音频轨道 - Peer ID: %s, 用户ID: %d, 轨道ID: %s, 流ID: %s", 
				peer.ID, peer.UserID, track.ID(), track.StreamID())
		} else if track.Kind() == webrtc.RTPCodecTypeVideo {
			trackKind = "video"
			log.Printf("📹 [Peer OnTrack] 收到视频轨道 - Peer ID: %s, 用户ID: %d, 轨道ID: %s, 流ID: %s", 
				peer.ID, peer.UserID, track.ID(), track.StreamID())
		}
		
		// 调用设置的回调函数
		if peer.onTrack != nil {
			log.Printf("✅ [Peer OnTrack] 调用回调函数 - Peer ID: %s, 用户ID: %d, 轨道类型: %s", 
				peer.ID, peer.UserID, trackKind)
			peer.onTrack(track, receiver)
		} else {
			log.Printf("⚠️  [Peer OnTrack] 警告：回调函数未设置 - Peer ID: %s, 用户ID: %d, 轨道类型: %s", 
				peer.ID, peer.UserID, trackKind)
		}
	})

	// OnICECandidate: 当生成 ICE candidate 时触发
	// ICE candidate 用于建立网络连接，需要发送给客户端
	pc.OnICECandidate(func(candidate *webrtc.ICECandidate) {
		if peer.onICE != nil {
			peer.onICE(candidate)
		}
	})

	// OnICEConnectionStateChange: 当 ICE 连接状态变化时触发
	// 可以用于监控连接状态（连接中、已连接、断开等）
	pc.OnICEConnectionStateChange(func(state webrtc.ICEConnectionState) {
		log.Printf("Peer %s ICE connection state changed: %s", peer.ID, state.String())
		if peer.onICEState != nil {
			peer.onICEState(state)
		}
	})

	// OnDataChannel: 当创建数据通道时触发
	// 数据通道用于传输非媒体数据（如文本消息、文件等）
	pc.OnDataChannel(func(dc *webrtc.DataChannel) {
		if peer.onDataChannel != nil {
			peer.onDataChannel(dc)
		}
	})

	return peer, nil
}

// SetOnTrack sets the callback for incoming tracks
func (p *Peer) SetOnTrack(callback func(*webrtc.TrackRemote, *webrtc.RTPReceiver)) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.onTrack = callback
}

// SetOnICE sets the callback for ICE candidates
func (p *Peer) SetOnICE(callback func(*webrtc.ICECandidate)) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.onICE = callback
}

// SetOnICEState sets the callback for ICE connection state changes
func (p *Peer) SetOnICEState(callback func(webrtc.ICEConnectionState)) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.onICEState = callback
}

// SetOnDataChannel sets the callback for data channels
func (p *Peer) SetOnDataChannel(callback func(*webrtc.DataChannel)) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.onDataChannel = callback
}

// AddTrack adds a track to the peer connection
func (p *Peer) AddTrack(track *webrtc.TrackLocalStaticRTP) (*webrtc.RTPSender, error) {
	return p.PC.AddTrack(track)
}

// GetQualityMonitor returns the quality monitor for this peer
func (p *Peer) GetQualityMonitor() *QualityMonitor {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.qualityMonitor
}

// SetQualityMonitor sets the quality monitor for this peer
func (p *Peer) SetQualityMonitor(monitor *QualityMonitor) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.qualityMonitor = monitor
}

// Close closes the peer connection and cancels all related goroutines
func (p *Peer) Close() error {
	p.mu.Lock()
	defer p.mu.Unlock()
	
	// 取消所有相关的 goroutine（包括转发任务）
	if p.cancel != nil {
		p.cancel()
		log.Printf("Cancelled all goroutines for peer %s", p.ID)
	}
	
	// Stop quality monitoring if active
	if p.qualityMonitor != nil {
		p.qualityMonitor.Stop()
		p.qualityMonitor = nil
	}
	
	if p.PC != nil {
		if err := p.PC.Close(); err != nil {
			log.Printf("Error closing peer connection: %v", err)
			return err
		}
	}
	
	log.Printf("Peer %s closed and all resources cleaned up", p.ID)
	return nil
}

// Context returns the context for this peer
func (p *Peer) Context() context.Context {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.ctx
}

// CreateOffer creates an offer for the peer connection
func (p *Peer) CreateOffer() (*webrtc.SessionDescription, error) {
	offer, err := p.PC.CreateOffer(nil)
	if err != nil {
		return nil, err
	}
	
	if err := p.PC.SetLocalDescription(offer); err != nil {
		return nil, err
	}
	
	return &offer, nil
}

// CreateAnswer 创建 WebRTC answer（应答）
// 
// 在 WebRTC 连接建立过程中：
// 1. 客户端发送 offer（提议）
// 2. SFU 接收 offer 并设置远程描述
// 3. SFU 创建 answer（应答）
// 4. SFU 将 answer 发送给客户端
// 5. 客户端设置远程描述，连接建立完成
//
// 返回创建的 answer SDP 和可能的错误
func (p *Peer) CreateAnswer() (*webrtc.SessionDescription, error) {
	// 创建 answer SDP（Session Description Protocol）
	// SDP 包含了媒体流信息、编解码器、网络信息等
	answer, err := p.PC.CreateAnswer(nil)
	if err != nil {
		return nil, err
	}
	
	// 设置本地描述（answer）
	// 这会让 PeerConnection 知道自己的媒体流配置
	if err := p.PC.SetLocalDescription(answer); err != nil {
		return nil, err
	}
	
	return &answer, nil
}

// SetRemoteDescription sets the remote description
func (p *Peer) SetRemoteDescription(desc webrtc.SessionDescription) error {
	return p.PC.SetRemoteDescription(desc)
}

// AddICECandidate adds an ICE candidate
func (p *Peer) AddICECandidate(candidate webrtc.ICECandidateInit) error {
	return p.PC.AddICECandidate(candidate)
}

