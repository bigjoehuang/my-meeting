package signaling

import (
	"log"
	"strings"
	"time"

	"github.com/pion/webrtc/v3"

	"meeting-app/internal/config"
	"meeting-app/internal/sfu"
)

// handleMessage handles incoming messages
func (c *Client) handleMessage(message *Message) {
	switch message.Type {
	case "offer":
		c.handleOffer(message)
	case "answer":
		c.handleAnswer(message)
	case "candidate":
		c.handleCandidate(message)
	case "mute":
		// Update local mute status
		muted, ok := message.Data["muted"].(bool)
		if ok {
			c.IsMuted = muted
		}
		byHost := false
		if byHostVal, ok := message.Data["by_host"].(bool); ok {
			byHost = byHostVal
		}

		// 确保广播消息中包含 user_id 字段（前端需要）
		if message.Data == nil {
			message.Data = make(map[string]interface{})
		}
		if _, exists := message.Data["user_id"]; !exists {
			message.Data["user_id"] = c.UserIDStr
		}

		// 记录收到 mute 消息的日志
		log.Printf("🎤 [收到麦克风状态] 用户ID: %s, 会议ID: %s, 静音状态: %v, 是否主持人操作: %v",
			c.UserIDStr, c.MeetingID, muted, byHost)

		// Broadcast status changes
		c.hub.broadcast <- message
		log.Printf("📤 [广播麦克风状态] 用户ID: %s, 会议ID: %s, 静音状态: %v, 已加入广播队列",
			c.UserIDStr, c.MeetingID, muted)
	case "video":
		// Update local video status
		if videoOn, ok := message.Data["video_on"].(bool); ok {
			c.IsVideoOn = videoOn
		}
		// Broadcast status changes
		c.hub.broadcast <- message
	case "screen_share_start":
		// Update local screen sharing status
		c.IsSharingScreen = true
		// Broadcast screen share start to other participants
		c.hub.broadcast <- message
		log.Printf("User %s started screen sharing in meeting %s", c.UserIDStr, c.MeetingID)
	case "screen_share_stop":
		// Update local screen sharing status
		c.IsSharingScreen = false
		// Broadcast screen share stop to other participants
		c.hub.broadcast <- message
		log.Printf("User %s stopped screen sharing in meeting %s", c.UserIDStr, c.MeetingID)
	case "screen_share":
		// Legacy support: handle generic screen_share message
		if sharing, ok := message.Data["sharing"].(bool); ok {
			c.IsSharingScreen = sharing
		}
		// Broadcast status changes
		c.hub.broadcast <- message
	case "chat":
		// Save chat message to database and then broadcast
		c.handleChatMessage(message)
	case "ping":
		// 处理心跳 ping 消息，回复 pong
		pongMsg := &Message{
			Type:      "pong",
			From:      "server",
			To:        c.UserIDStr,
			MeetingID: c.MeetingID,
			Data:      make(map[string]interface{}),
		}
		c.SendMessage(pongMsg)
	case "pong":
		// 处理心跳 pong 消息，静默处理（不需要回复）
		// 前端发送 pong 作为对服务器 ping 的响应
		// 这里可以记录心跳时间，但通常不需要额外处理
	default:
		log.Printf("Unknown message type: %s", message.Type)
	}
}

// handleChatMessage handles chat messages: broadcasts immediately, saves to database asynchronously
func (c *Client) handleChatMessage(message *Message) {
	// Extract content from message
	content, ok := message.Data["content"].(string)
	if !ok || content == "" {
		log.Printf("Invalid chat message content")
		return
	}

	messageType := "text"
	if msgType, ok := message.Data["message_type"].(string); ok {
		messageType = msgType
	}

	// 先立即广播消息，保证实时性
	// 添加临时 ID 和时间戳（如果还没有）
	if message.Data == nil {
		message.Data = make(map[string]interface{})
	}
	if _, exists := message.Data["id"]; !exists {
		message.Data["id"] = time.Now().UnixNano() // 临时 ID
	}
	if _, exists := message.Data["sent_at"]; !exists {
		message.Data["sent_at"] = time.Now().Format("2006-01-02T15:04:05Z07:00")
	}

	// 立即广播消息（不等待数据库保存）
	c.hub.broadcast <- message

	// 异步保存到数据库（不阻塞消息广播）
	go func() {
		if c.hub.chatService != nil && c.hub.meetingService != nil {
			// Get meeting by UUID to get numeric ID
			meeting, err := c.hub.meetingService.GetMeetingByMeetingID(c.MeetingID)
			if err == nil && meeting != nil {
				// Save message to database
				savedMessage, err := c.hub.chatService.SendMessage(meeting.ID, c.UserID, messageType, content)
				if err == nil && savedMessage != nil {
					log.Printf("Saved chat message to database: ID=%d, MeetingID=%d, UserID=%d",
						savedMessage.ID, meeting.ID, c.UserID)
					// 可选：发送更新消息，包含数据库 ID（如果需要）
					// 但为了实时性，我们不再发送更新消息
				} else {
					log.Printf("Failed to save chat message to database: %v", err)
				}
			} else {
				log.Printf("Failed to get meeting by UUID %s: %v", c.MeetingID, err)
			}
		}
	}()
}

// handleOffer 处理客户端发送的 WebRTC offer（提议）
//
// 这是 WebRTC 连接建立的关键步骤：
// 1. 客户端创建 offer 并发送给服务器
// 2. 服务器接收 offer，创建 Peer 连接（如果不存在）
// 3. 服务器设置远程描述（客户端的 offer）
// 4. 服务器创建 answer（应答）
// 5. 服务器将 answer 发送回客户端
// 6. 客户端设置远程描述（服务器的 answer），连接建立完成
func (c *Client) handleOffer(message *Message) {
	log.Printf("Handling offer from user %s in meeting %s", c.UserIDStr, c.MeetingID)

	// 获取或创建房间
	// 每个会议对应一个房间，房间中管理着该会议的所有参与者
	room := c.hub.GetSFU().GetOrCreateRoom(c.MeetingID)
	log.Printf("Got room for meeting %s", c.MeetingID)

	// 如果 Peer 连接不存在，则创建
	// 每个客户端对应一个 Peer 连接，用于传输媒体流
	if c.peer == nil {
		peer, err := c.hub.GetSFU().CreatePeer(room, c.UserID)
		if err != nil {
			log.Printf("Error creating peer: %v", err)
			return
		}
		c.peer = peer
		log.Printf("Created peer %s for user %s", peer.ID, c.UserIDStr)

		// 设置媒体流接收回调
		// 当客户端开始发送音频/视频流时，会触发此回调
		// 回调会将媒体流转发给房间中的其他所有客户端
		// 注意：这里会覆盖 room.AddPeer 中设置的回调，但两个回调都调用 ForwardTrack，所以功能一致
		peer.SetOnTrack(func(track *webrtc.TrackRemote, receiver *webrtc.RTPReceiver) {
			trackKind := "unknown"
			if track.Kind() == webrtc.RTPCodecTypeAudio {
				trackKind = "audio"
			} else if track.Kind() == webrtc.RTPCodecTypeVideo {
				trackKind = "video"
			}
		log.Printf("📥 [MessageHandler OnTrack] 收到轨道 - 用户ID: %s, Peer ID: %s, 轨道类型: %s, 轨道ID: %s, 流ID: %s", 
			c.UserIDStr, c.peer.ID, trackKind, track.ID(), track.StreamID())
		log.Printf("🔔 [MessageHandler OnTrack] 准备调用 ForwardTrack - 用户ID: %s, Peer ID: %s", c.UserIDStr, c.peer.ID)
		room.ForwardTrack(c.peer.ID, track, receiver)
		log.Printf("✅ [MessageHandler OnTrack] ForwardTrack 调用完成 - 用户ID: %s, Peer ID: %s", c.UserIDStr, c.peer.ID)
		})

		// 设置 ICE candidate 回调
		// 当生成 ICE candidate 时，需要发送给客户端
		// ICE candidate 用于建立网络连接（NAT 穿透）
		peer.SetOnICE(func(candidate *webrtc.ICECandidate) {
			if candidate != nil {
				candidateMsg := &Message{
					Type:      "candidate",
					From:      "server",
					To:        c.UserIDStr,
					MeetingID: c.MeetingID,
					Data: map[string]interface{}{
						"candidate":     candidate.ToJSON().Candidate,
						"sdpMLineIndex": candidate.ToJSON().SDPMLineIndex,
						"sdpMid":        candidate.ToJSON().SDPMid,
					},
				}
				c.SendMessage(candidateMsg)
			}
		})

		// 设置 ICE 连接状态监控（如果启用）
		cfg := config.GetConfig()
		if cfg.WebRTC.ICE.EnableMonitoring {
			peer.SetOnICEState(func(state webrtc.ICEConnectionState) {
				log.Printf("User %s (peer %s) ICE state: %s", c.UserIDStr, c.peer.ID, state.String())

				// 如果连接失败，记录警告
				if state == webrtc.ICEConnectionStateFailed || state == webrtc.ICEConnectionStateDisconnected {
					log.Printf("Warning: User %s ICE connection state is %s", c.UserIDStr, state.String())
				}

				// 如果连接成功，记录信息并启动质量监控
				if state == webrtc.ICEConnectionStateConnected || state == webrtc.ICEConnectionStateCompleted {
					log.Printf("User %s ICE connection established successfully", c.UserIDStr)

					// 启动质量监控和自适应码率
					monitor := sfu.NewQualityMonitor(c.peer.ID, c.peer.PC)
					monitor.SetOnQualityChange(func(quality *sfu.ConnectionQuality) {
						// 根据质量调整码率（自适应）
						adjustBitrateBasedOnQuality(c.peer, quality, cfg)

						// 发送信号强度给客户端
						// 1. 发送给自己的信号强度
						signalMsg := &Message{
							Type:      "signal_strength",
							From:      "server",
							To:        c.UserIDStr,
							MeetingID: c.MeetingID,
							Data: map[string]interface{}{
								"user_id":         c.UserIDStr,
								"signal_strength": quality.SignalStrength,
							},
						}
						// log.Printf("📶 [信号强度] 发送给用户 %s 的信号强度: %d (丢包率: %.2f%%, RTT: %dms, 抖动: %dms)",
						// 	c.UserIDStr, quality.SignalStrength, quality.PacketLossRate*100, quality.RTT, quality.Jitter)

						c.SendMessage(signalMsg)

						// 2. 发送给主持人（如果当前用户不是主持人）
						// 主持人可以看到所有参与者的信号强度
						c.sendSignalStrengthToHost(quality.SignalStrength)
					})
					monitor.Start(5 * time.Second) // 每5秒监控一次
					c.peer.SetQualityMonitor(monitor)
				}
			})
		}
	}

	// 从消息中解析 offer SDP
	// SDP (Session Description Protocol) 包含媒体流信息、编解码器等
	offerSDP, ok := message.Data["sdp"].(string)
	if !ok {
		log.Printf("Invalid offer format: %+v", message.Data)
		return
	}

	log.Printf("Parsed offer SDP, length: %d", len(offerSDP))

	// 检查 offer SDP 中是否包含音频媒体部分
	hasAudio := strings.Contains(offerSDP, "m=audio")
	hasVideo := strings.Contains(offerSDP, "m=video")
	log.Printf("Offer SDP contains audio: %v, video: %v", hasAudio, hasVideo)

	if !hasAudio {
		log.Printf("⚠️  WARNING: Offer SDP does not contain audio media section!")
		// 打印 offer SDP 的前几行用于调试
		lines := strings.Split(offerSDP, "\n")
		if len(lines) > 20 {
			log.Printf("First 20 lines of offer SDP:")
			for i, line := range lines[:20] {
				log.Printf("  %d: %s", i+1, line)
			}
		}
	} else {
		// 打印音频相关的 SDP 行
		log.Printf("========== Offer SDP Audio Section ==========")
		lines := strings.Split(offerSDP, "\n")
		inAudioSection := false
		for i, line := range lines {
			if strings.HasPrefix(line, "m=audio") {
				inAudioSection = true
			} else if strings.HasPrefix(line, "m=") {
				inAudioSection = false
			}
			if inAudioSection || strings.HasPrefix(line, "m=audio") {
				log.Printf("  %d: %s", i+1, line)
			}
		}
		log.Printf("=============================================")
	}

	// 构建 SessionDescription 对象
	offer := webrtc.SessionDescription{
		Type: webrtc.SDPTypeOffer,
		SDP:  offerSDP,
	}

	// 设置远程描述（客户端的 offer）
	// 这会让 PeerConnection 知道客户端的媒体流配置
	if err := c.peer.SetRemoteDescription(offer); err != nil {
		log.Printf("Error setting remote description: %v", err)
		return
	}
	log.Printf("Set remote description successfully")

	// 创建 answer（应答）
	// answer 包含服务器的媒体流配置
	answer, err := c.peer.CreateAnswer()
	if err != nil {
		log.Printf("Error creating answer: %v", err)
		return
	}
	log.Printf("Created answer successfully, SDP length: %d", len(answer.SDP))

	// 检查 answer SDP 中是否包含音频媒体部分
	answerHasAudio := strings.Contains(answer.SDP, "m=audio")
	answerHasVideo := strings.Contains(answer.SDP, "m=video")
	log.Printf("Answer SDP contains audio: %v, video: %v", answerHasAudio, answerHasVideo)

	if !answerHasAudio {
		log.Printf("⚠️  WARNING: Answer SDP does not contain audio media section!")
	} else {
		// 打印音频相关的 SDP 行
		log.Printf("========== Answer SDP Audio Section (before optimization) ==========")
		lines := strings.Split(answer.SDP, "\n")
		inAudioSection := false
		for i, line := range lines {
			if strings.HasPrefix(line, "m=audio") {
				inAudioSection = true
			} else if strings.HasPrefix(line, "m=") {
				inAudioSection = false
			}
			if inAudioSection || strings.HasPrefix(line, "m=audio") {
				log.Printf("  %d: %s", i+1, line)
			}
		}
		log.Printf("===================================================================")
	}

	// Optimize SDP for better audio quality
	// This reorders codecs to prioritize Opus and configures audio parameters
	optimizedSDP := sfu.OptimizeSDP(answer.SDP)
	answer.SDP = optimizedSDP

	// 检查优化后的 SDP 是否仍然包含音频
	optimizedHasAudio := strings.Contains(optimizedSDP, "m=audio")
	if !optimizedHasAudio && answerHasAudio {
		log.Printf("⚠️  WARNING: Audio section was removed during SDP optimization!")
	} else if optimizedHasAudio {
		log.Printf("✓ Optimized answer SDP still contains audio section")
	}

	// 将 answer 发送回客户端
	// 客户端收到 answer 后，会设置远程描述，完成连接建立
	answerMsg := &Message{
		Type:      "answer",
		From:      "server",
		To:        c.UserIDStr,
		MeetingID: c.MeetingID,
		Data: map[string]interface{}{
			"sdp":  answer.SDP,
			"type": answer.Type.String(),
		},
	}
	c.SendMessage(answerMsg)
	log.Printf("Sent optimized answer to user %s", c.UserIDStr)
}

// handleAnswer 处理客户端发送的 WebRTC answer（应答）
//
// 注意：在 SFU 模式中，通常是由服务器创建 answer 并发送给客户端
// 但为了兼容性，也支持客户端发送 answer 的情况
func (c *Client) handleAnswer(message *Message) {
	if c.peer == nil {
		log.Printf("No peer connection for answer")
		return
	}

	// 从消息中解析 answer SDP
	answerSDP, ok := message.Data["sdp"].(string)
	if !ok {
		log.Printf("Invalid answer format")
		return
	}

	answer := webrtc.SessionDescription{
		Type: webrtc.SDPTypeAnswer,
		SDP:  answerSDP,
	}

	// 设置远程描述（客户端的 answer）
	if err := c.peer.SetRemoteDescription(answer); err != nil {
		log.Printf("Error setting remote description: %v", err)
		return
	}
}

// handleCandidate 处理客户端发送的 ICE candidate
//
// ICE candidate 用于建立网络连接（NAT 穿透）
// 客户端和服务器需要交换多个 ICE candidates 才能找到最佳连接路径
func (c *Client) handleCandidate(message *Message) {
	if c.peer == nil {
		log.Printf("No peer connection for candidate")
		return
	}

	// 从消息中解析 ICE candidate
	candidateStr, ok := message.Data["candidate"].(string)
	if !ok {
		log.Printf("Invalid candidate format")
		return
	}

	candidate := webrtc.ICECandidateInit{
		Candidate: candidateStr,
	}

	// 添加 ICE candidate 到 PeerConnection
	// 这会让 WebRTC 尝试使用这个候选路径建立连接
	if err := c.peer.AddICECandidate(candidate); err != nil {
		log.Printf("Error adding ICE candidate: %v", err)
		return
	}
}
