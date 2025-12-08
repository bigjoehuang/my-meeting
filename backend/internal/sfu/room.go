package sfu

import (
	"context"
	"fmt"
	"log"
	"strings"
	"sync"
	"time"

	"meeting-app/internal/config"
	"meeting-app/internal/recording"

	"github.com/pion/webrtc/v3"
)

// Room 表示一个会议房间
// 每个房间对应一个会议，房间中管理着该会议的所有参与者（Peer）
// 房间负责将每个参与者的媒体流转发给其他所有参与者
type Room struct {
	ID        string               // 房间的唯一标识符
	MeetingID string               // 对应的会议 ID
	Peers     map[string]*Peer     // 房间中的所有 Peer（参与者），key 是 Peer ID
	mu        sync.RWMutex         // 读写锁，保证并发安全
	config    webrtc.Configuration // WebRTC 配置，包含 STUN/TURN 服务器信息
	recorder  *recording.Recorder  // 录制器（如果正在录制）
}

// NewRoom 创建一个新的房间
// 房间会从配置中读取 STUN/TURN 服务器信息，用于 WebRTC 连接建立
func NewRoom(id string, meetingID string) *Room {
	cfg := config.GetConfig()

	// 从配置中构建 ICE 服务器列表
	// ICE (Interactive Connectivity Establishment) 用于 NAT 穿透和网络连接建立
	iceServers := []webrtc.ICEServer{}

	// 添加 STUN 服务器
	// STUN (Session Traversal Utilities for NAT) 用于发现公网 IP 和端口
	for _, stun := range cfg.WebRTC.STUNServers {
		iceServers = append(iceServers, webrtc.ICEServer{
			URLs: []string{stun},
		})
	}

	// 添加 TURN 服务器
	// TURN (Traversal Using Relays around NAT) 用于在无法直接连接时中继流量
	for _, turn := range cfg.WebRTC.TURNServers {
		iceServers = append(iceServers, webrtc.ICEServer{
			URLs: []string{turn},
		})
	}

	// 如果没有配置服务器，使用默认的 Google STUN 服务器
	if len(iceServers) == 0 {
		iceServers = append(iceServers, webrtc.ICEServer{
			URLs: []string{"stun:stun.l.google.com:19302"},
		})
	}

	// Note: ICE candidate policy configuration is handled at the PeerConnection level
	// in pion/webrtc v3, it's not directly configurable via Configuration struct
	// The policy is determined by the ICE servers provided (STUN vs TURN)
	// For "relay" policy, only provide TURN servers
	// For "all" policy (default), provide both STUN and TURN servers

	iceConfig := cfg.WebRTC.ICE
	if iceConfig.ICECandidatePolicy == "relay" {
		// For relay-only policy, only use TURN servers
		iceServers = []webrtc.ICEServer{}
		for _, turn := range cfg.WebRTC.TURNServers {
			iceServers = append(iceServers, webrtc.ICEServer{
				URLs: []string{turn},
			})
		}
		// If no TURN servers, fall back to default STUN
		if len(iceServers) == 0 {
			iceServers = append(iceServers, webrtc.ICEServer{
				URLs: []string{"stun:stun.l.google.com:19302"},
			})
		}
	}

	webrtcConfig := webrtc.Configuration{
		ICEServers: iceServers,
	}

	return &Room{
		ID:        id,
		MeetingID: meetingID,
		Peers:     make(map[string]*Peer),
		config:    webrtcConfig,
	}
}

// AddPeer 将一个新的 Peer 添加到房间中
// 当 Peer 加入时，会设置媒体流接收回调，用于将接收到的媒体流转发给其他 Peer
func (r *Room) AddPeer(peer *Peer) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.Peers[peer.ID] = peer

	// 设置媒体流接收回调
	// 当这个 Peer 接收到来自客户端的媒体流（音频/视频）时，会触发此回调
	// 回调会将媒体流转发给房间中的其他所有 Peer
	// 注意：如果 message_handler.go 中也设置了回调，这里的回调会被覆盖
	// 但两个回调都调用 ForwardTrack，所以功能一致
	peer.SetOnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
		trackKind := "unknown"
		if track.Kind() == webrtc.RTPCodecTypeAudio {
			trackKind = "audio"
		} else if track.Kind() == webrtc.RTPCodecTypeVideo {
			trackKind = "video"
		}
		log.Printf("📥 [Room AddPeer OnTrack] 收到轨道 - 用户ID: %d, Peer ID: %s, 轨道类型: %s, 轨道ID: %s, 流ID: %s",
			peer.UserID, peer.ID, trackKind, track.ID(), track.StreamID())
		log.Printf("🔔 [Room AddPeer OnTrack] 准备调用 ForwardTrack - 用户ID: %d, Peer ID: %s", peer.UserID, peer.ID)
		r.ForwardTrack(peer.ID, track, receiver)
		log.Printf("✅ [Room AddPeer OnTrack] ForwardTrack 调用完成 - 用户ID: %d, Peer ID: %s", peer.UserID, peer.ID)
	})

	log.Printf("✅ [Room] Peer %s (用户ID: %d) 已添加到房间 %s (总Peer数: %d)", peer.ID, peer.UserID, r.ID, len(r.Peers))
}

// RemovePeer removes a peer from the room
func (r *Room) RemovePeer(peerID string) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if peer, ok := r.Peers[peerID]; ok {
		peer.Close()
		delete(r.Peers, peerID)
		log.Printf("Peer %s removed from room %s (remaining: %d)", peerID, r.ID, len(r.Peers))
	}
}

// GetPeer returns a peer by ID
func (r *Room) GetPeer(peerID string) (*Peer, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	peer, ok := r.Peers[peerID]
	return peer, ok
}

// GetPeers returns all peers in the room
func (r *Room) GetPeers() []*Peer {
	r.mu.RLock()
	defer r.mu.RUnlock()

	peers := make([]*Peer, 0, len(r.Peers))
	for _, peer := range r.Peers {
		peers = append(peers, peer)
	}
	return peers
}

// SetRecorder sets the recorder for this room
func (r *Room) SetRecorder(rec *recording.Recorder) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.recorder = rec
}

// GetRecorder returns the recorder for this room
func (r *Room) GetRecorder() *recording.Recorder {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.recorder
}

// ForwardTrack 将来自一个 Peer 的媒体流转发给房间中的其他所有 Peer
// 这是 SFU 的核心功能：选择性转发
//
// 工作流程：
// 1. 客户端 A 发送媒体流到 SFU
// 2. SFU 接收媒体流（track）
// 3. SFU 为房间中的其他每个 Peer（客户端 B、C、D...）创建本地轨道
// 4. SFU 将接收到的 RTP 数据包转发给每个 Peer 的本地轨道
// 5. 每个客户端收到其他客户端的独立媒体流
// 6. 如果正在录制，同时将媒体流发送到录制器
//
// 参数：
//   - sourcePeerID: 发送媒体流的 Peer ID（源 Peer）
//   - track: 接收到的媒体流轨道（音频或视频）
//   - receiver: RTP 接收器
func (r *Room) ForwardTrack(sourcePeerID string, track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
	// 获取源Peer的用户ID
	r.mu.RLock()
	sourcePeer, hasSourcePeer := r.Peers[sourcePeerID]
	sourceUserID := int64(0)
	if hasSourcePeer {
		sourceUserID = sourcePeer.UserID
	}
	r.mu.RUnlock()

	// 首先输出 ForwardTrack 被调用的日志
	log.Printf("🔔 [音频转发] ForwardTrack 被调用 - 源Peer: %s, 源用户ID: %d, 轨道类型: %s, 轨道ID: %s, 流ID: %s",
		sourcePeerID, sourceUserID, track.Kind(), track.ID(), track.StreamID())

	// Determine track type for logging
	trackType := "video"
	if track.Kind() == webrtc.RTPCodecTypeAudio {
		trackType = "audio"
		log.Printf("🎤 [音频转发] 收到音频轨道 - 源用户ID: %d, 源Peer: %s, 轨道ID: %s, 流ID: %s", sourceUserID, sourcePeerID, track.ID(), track.StreamID())
	}
	// Check if it's a screen share track (usually has "screen" in stream ID or track ID)
	isScreenShare := false
	if track.StreamID() != "" {
		// Screen share tracks typically have "screen" in the stream ID
		// This is a heuristic - actual implementation depends on client
		isScreenShare = len(track.StreamID()) > 0 && (track.StreamID() == "screen" ||
			len(track.StreamID()) > 6 && track.StreamID()[:6] == "screen")
	}

	if isScreenShare {
		log.Printf("Forwarding screen share track %s from peer %s to other peers", track.ID(), sourcePeerID)
	} else {
		log.Printf("Forwarding %s track %s (kind: %s) from peer %s to other peers",
			trackType, track.ID(), track.Kind(), sourcePeerID)
	}

	// Check if recording is active and add track to recorder
	r.mu.RLock()
	rec := r.recorder
	sourcePeer, hasPeer := r.Peers[sourcePeerID]
	r.mu.RUnlock()

	if rec != nil && rec.IsActive() && hasPeer && track.Kind() == webrtc.RTPCodecTypeAudio {
		// Only record audio tracks (not screen share video)
		rec.AddTrack(sourcePeerID, sourcePeer.UserID, track)
	}

	// 获取需要转发到的所有其他 Peer（不包括发送者自己）
	r.mu.RLock()
	peersToForward := make([]*Peer, 0)
	for peerID, peer := range r.Peers {
		if peerID != sourcePeerID {
			peersToForward = append(peersToForward, peer)
		}
	}
	r.mu.RUnlock()

	if len(peersToForward) == 0 {
		log.Printf("No other peers to forward track to")
		return
	}

	// 记录房间中所有Peer的信息，用于诊断（在转发开始前输出）
	r.mu.RLock()
	allPeerInfo := make([]string, 0, len(r.Peers))
	for peerID, p := range r.Peers {
		allPeerInfo = append(allPeerInfo, fmt.Sprintf("Peer %s (用户ID: %d)", peerID, p.UserID))
	}
	r.mu.RUnlock()

	if track.Kind() == webrtc.RTPCodecTypeAudio {
		log.Printf("✅ [音频转发] 开始转发音频轨道 - 源用户ID: %d, 源Peer: %s, 目标Peer数量: %d, 房间中所有Peer: [%s]",
			sourceUserID, sourcePeerID, len(peersToForward), strings.Join(allPeerInfo, ", "))
	} else {
		log.Printf("Started forwarding track from peer %s to %d peers", sourcePeerID, len(peersToForward))
	}

	// 为每个目标 Peer 创建本地轨道并转发媒体流
	for _, peer := range peersToForward {
		if track.Kind() == webrtc.RTPCodecTypeAudio {
			log.Printf("🎤 [音频转发] 开始为Peer创建音频轨道 - 源用户ID: %d, 目标用户ID: %d, 源Peer: %s, 目标Peer: %s, 轨道ID: %s", sourceUserID, peer.UserID, sourcePeerID, peer.ID, track.ID())
		}

		// 创建本地轨道，用于转发媒体流
		// 本地轨道会添加到目标 Peer 的连接中，客户端会收到这个轨道
		codec := track.Codec()
		if track.Kind() == webrtc.RTPCodecTypeAudio {
			log.Printf("🎤 [音频转发] 创建本地轨道 - 源用户ID: %d, 目标用户ID: %d, 编解码器: %s, MimeType: %s, 轨道ID: %s", sourceUserID, peer.UserID, codec.MimeType, codec.MimeType, track.ID())
		}

		localTrack, err := webrtc.NewTrackLocalStaticRTP(
			codec.RTPCodecCapability, // 使用相同的编解码器
			track.ID(),               // 使用相同的轨道 ID
			track.StreamID(),         // 使用相同的流 ID
		)
		if err != nil {
			log.Printf("❌ [音频转发] 创建本地轨道失败 - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 错误: %v", sourceUserID, peer.UserID, peer.ID, err)
			continue
		}

		// 验证本地轨道的类型
		if track.Kind() == webrtc.RTPCodecTypeAudio {
			log.Printf("🎤 [音频转发] 本地轨道创建成功 - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 轨道ID: %s, 编解码器: %s", sourceUserID, peer.UserID, peer.ID, localTrack.ID(), codec.MimeType)
		}

		// 将本地轨道添加到目标 Peer 的连接中
		// 这样目标客户端就能接收到这个媒体流
		sender, err := peer.AddTrack(localTrack)
		if err != nil {
			log.Printf("❌ [音频转发] 添加轨道到Peer失败 - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 错误: %v", sourceUserID, peer.UserID, peer.ID, err)
			continue
		}

		if track.Kind() == webrtc.RTPCodecTypeAudio {
			log.Printf("✅ [音频转发] 音频轨道已添加到Peer - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 发送者ID: %s", sourceUserID, peer.UserID, peer.ID, sender.Track().ID())
		}

		// 在单独的 goroutine 中转发 RTP 数据包
		// 使用 context 控制 goroutine 生命周期，确保可以正确清理
		go func(peer *Peer, localTrack *webrtc.TrackLocalStaticRTP, sender *webrtc.RTPSender) {
			// 获取目标 Peer 的 context，用于控制 goroutine 生命周期
			// 使用 context.Context 接口来确保 context 包被使用
			var ctx context.Context = peer.Context()

			if track.Kind() == webrtc.RTPCodecTypeAudio {
				log.Printf("🎤 [音频转发] 开始读取音频数据包 - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 轨道ID: %s", sourceUserID, peer.UserID, peer.ID, track.ID())
			}

			buf := make([]byte, 1500) // RTP 数据包缓冲区（最大 1500 字节）
			packetCount := 0
			lastLogTime := time.Now()

			for {
				// 检查 context 是否已取消（Peer 已关闭）
				select {
				case <-ctx.Done(): // 使用 context.Done() 来检查取消状态
					if track.Kind() == webrtc.RTPCodecTypeAudio {
						log.Printf("🛑 [音频转发] 收到停止信号，停止转发音频轨道 - 源用户ID: %d, 目标用户ID: %d, 源Peer: %s, 目标Peer: %s, 总转发数据包数: %d", sourceUserID, peer.UserID, sourcePeerID, peer.ID, packetCount)
					} else {
						log.Printf("Stopped forwarding track to peer %s (context cancelled)", peer.ID)
					}
					return
				default:
					// 继续执行转发逻辑
				}

				// 从源轨道读取 RTP 数据包
				// 使用带超时的读取，避免阻塞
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
				var n int
				var readErr error
				select {
				case <-ctx.Done(): // 使用 context.Done() 来检查取消状态
					if track.Kind() == webrtc.RTPCodecTypeAudio {
						log.Printf("🛑 [音频转发] 收到停止信号，停止转发音频轨道 - 源用户ID: %d, 目标用户ID: %d, 源Peer: %s, 目标Peer: %s, 总转发数据包数: %d", sourceUserID, peer.UserID, sourcePeerID, peer.ID, packetCount)
					}
					return
				case result := <-readDone:
					n = result.n
					readErr = result.err
					if readErr != nil {
						if track.Kind() == webrtc.RTPCodecTypeAudio {
							log.Printf("❌ [音频转发] 读取音频数据包失败 - 源用户ID: %d, 目标用户ID: %d, 源Peer: %s, 目标Peer: %s, 错误: %v, 已转发数据包数: %d", sourceUserID, peer.UserID, sourcePeerID, peer.ID, readErr, packetCount)
						} else {
							log.Printf("Error reading track from peer %s: %v", sourcePeerID, readErr)
						}
						return
					}

					if n == 0 {
						continue
					}
				}

				// 将 RTP 数据包写入目标 Peer 的本地轨道
				// 这样数据包就会被发送到目标客户端
				if _, err := localTrack.Write(buf[:n]); err != nil {
					if track.Kind() == webrtc.RTPCodecTypeAudio {
						log.Printf("❌ [音频转发] 写入音频数据包失败 - 源用户ID: %d, 目标用户ID: %d, 源Peer: %s, 目标Peer: %s, 错误: %v, 已转发数据包数: %d", sourceUserID, peer.UserID, sourcePeerID, peer.ID, err, packetCount)
					} else {
						log.Printf("Error writing to local track for peer %s: %v", peer.ID, err)
					}
					return
				}

				packetCount++

				// 每 5 秒输出一次统计信息（避免日志过多）
				now := time.Now()
				if now.Sub(lastLogTime) >= 5*time.Second {
					if track.Kind() == webrtc.RTPCodecTypeAudio {
						log.Printf("📊 [音频转发] 数据包转发统计 - 源用户ID: %d, 目标用户ID: %d, 目标Peer: %s, 已转发数据包数: %d, 数据包大小: %d 字节", sourceUserID, peer.UserID, peer.ID, packetCount, n)
					}
					lastLogTime = now
				}
			}
		}(peer, localTrack, sender)
	}

	// 转发任务已启动（所有 goroutine 已创建）
	if track.Kind() == webrtc.RTPCodecTypeAudio {
		log.Printf("✅ [音频转发] 所有转发任务已启动 - 源用户ID: %d, 源Peer: %s, 目标Peer数量: %d",
			sourceUserID, sourcePeerID, len(peersToForward))
	}
}

// Close closes the room and all peer connections
func (r *Room) Close() {
	r.mu.Lock()
	defer r.mu.Unlock()

	for _, peer := range r.Peers {
		peer.Close()
	}
	r.Peers = make(map[string]*Peer)
	log.Printf("Room %s closed", r.ID)
}
