package signaling

import (
	"sync"

	"meeting-app/internal/logger"
	"meeting-app/internal/sfu"
	"meeting-app/internal/service"
)

// Hub maintains the set of active clients and broadcasts messages to clients
type Hub struct {
	// Registered clients by meeting ID
	meetings map[string]map[*Client]bool

	// Inbound messages from the clients
	broadcast chan *Message

	// Register requests from the clients
	register chan *Client

	// Unregister requests from clients
	unregister chan *Client

	// SFU instance for WebRTC media handling
	sfu *sfu.SFU

	// Chat service for persisting messages
	chatService service.ChatService

	// Meeting service for looking up meeting by UUID
	meetingService service.MeetingService

	// Mutex for thread-safe access
	mu sync.RWMutex
}

// NewHub creates a new Hub instance
func NewHub(chatService service.ChatService, meetingService service.MeetingService) *Hub {
	return &Hub{
		meetings:      make(map[string]map[*Client]bool),
		broadcast:     make(chan *Message),
		register:      make(chan *Client),
		unregister:    make(chan *Client),
		sfu:           sfu.NewSFU(),
		chatService:   chatService,
		meetingService: meetingService,
	}
}

// GetSFU returns the SFU instance
func (h *Hub) GetSFU() *sfu.SFU {
	return h.sfu
}

// SetSFU sets the SFU instance
func (h *Hub) SetSFU(sfuInstance *sfu.SFU) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.sfu = sfuInstance
}

// Run starts the hub
func (h *Hub) Run() {
	for {
		select {
		case client := <-h.register:
			h.registerClient(client)

		case client := <-h.unregister:
			h.unregisterClient(client)

		case message := <-h.broadcast:
			h.broadcastMessage(message)
		}
	}
}

// registerClient registers a new client
func (h *Hub) registerClient(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	// 检查是否有同一用户在同一会议中的旧连接，如果有则断开
	if h.meetings[client.MeetingID] != nil {
		for oldClient := range h.meetings[client.MeetingID] {
			if oldClient.UserID == client.UserID && oldClient != client {
				// 发现同一用户的旧连接，断开它
				logger.WithFields(map[string]interface{}{
					"user_id":    client.UserID,
					"meeting_id": client.MeetingID,
					"reason":     "new device joined",
				}).Info("Disconnecting old client due to new device join")
				
				// 发送被踢出消息给旧客户端
				kickMessage := &Message{
					Type:      "kicked",
					From:      "server",
					MeetingID: client.MeetingID,
					Data: map[string]interface{}{
						"user_id": client.UserIDStr,
						"reason":  "您已在其他设备上加入会议",
					},
				}
				select {
				case oldClient.send <- kickMessage:
				default:
				}
				
				// 断开旧连接（异步处理，避免阻塞）
				delete(h.meetings[client.MeetingID], oldClient)
				close(oldClient.send)
				go func() {
					defer func() {
						if r := recover(); r != nil {
							logger.WithFields(map[string]interface{}{
								"error": r,
							}).Error("Error closing old client connection")
						}
					}()
					oldClient.conn.Close()
				}()
			}
		}
	}

	if h.meetings[client.MeetingID] == nil {
		h.meetings[client.MeetingID] = make(map[*Client]bool)
	}
	h.meetings[client.MeetingID][client] = true

	logger.WithFields(map[string]interface{}{
		"user_id":    client.UserID,
		"meeting_id": client.MeetingID,
		"total":      len(h.meetings[client.MeetingID]),
	}).Info("Client registered")

	// Send join notification to other clients in the meeting
	// Include media state information
	joinMessage := &Message{
		Type:      "join",
		From:      "server",
		MeetingID: client.MeetingID,
		Data: map[string]interface{}{
			"user_id":          client.UserIDStr,
			"username":         client.Username,
			"nickname":         client.Username,
			"is_muted":         client.IsMuted,
			"is_video_on":      client.IsVideoOn,
			"is_sharing_screen": client.IsSharingScreen,
		},
	}
	
	// Send connection success message to the newly joined client
	connectedMessage := &Message{
		Type:      "connected",
		From:      "server",
		MeetingID: client.MeetingID,
		Data: map[string]interface{}{
			"user_id":  client.UserIDStr,
			"message":  "WebSocket connected successfully",
		},
	}
	select {
	case client.send <- connectedMessage:
	default:
		close(client.send)
		delete(h.meetings[client.MeetingID], client)
	}
	
	// Broadcast join notification to other clients (not the newly joined one)
	for c := range h.meetings[client.MeetingID] {
		if c != client {
			select {
			case c.send <- joinMessage:
			default:
				close(c.send)
				delete(h.meetings[client.MeetingID], c)
			}
		}
	}
}

// unregisterClient unregisters a client
func (h *Hub) unregisterClient(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	if clients, ok := h.meetings[client.MeetingID]; ok {
		if _, exists := clients[client]; exists {
			delete(clients, client)
			close(client.send)

			// Send leave notification to other clients with complete user information
			leaveMessage := &Message{
				Type:      "leave",
				From:      "server",
				MeetingID: client.MeetingID,
				Data: map[string]interface{}{
					"user_id":  client.UserIDStr,
					"username": client.Username,
					"nickname": client.Username, // Use username as nickname if not available
				},
			}

			// Try to get user information from database for more accurate nickname
			if h.meetingService != nil {
				meeting, err := h.meetingService.GetMeetingByMeetingID(client.MeetingID)
				if err == nil && meeting != nil {
					participants, err := h.meetingService.GetMeetingParticipantsWithUsers(meeting.ID)
					if err == nil {
						for _, p := range participants {
							if p.UserID == client.UserID {
								if p.Nickname != "" {
									leaveMessage.Data["nickname"] = p.Nickname
								}
								if p.Username != "" {
									leaveMessage.Data["username"] = p.Username
								}
								break
							}
						}
					}
				}
			}

			for c := range clients {
				select {
				case c.send <- leaveMessage:
				default:
					close(c.send)
					delete(clients, c)
				}
			}

			if len(clients) == 0 {
				delete(h.meetings, client.MeetingID)
			}

			logger.WithFields(map[string]interface{}{
				"user_id":   client.UserID,
				"meeting_id": client.MeetingID,
				"remaining": len(clients),
			}).Info("Client unregistered")
		}
	}
}

// broadcastMessage broadcasts a message to clients in the same meeting
func (h *Hub) broadcastMessage(message *Message) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	clients, ok := h.meetings[message.MeetingID]
	if !ok {
		logger.WithFields(map[string]interface{}{
			"meeting_id": message.MeetingID,
			"message_type": message.Type,
		}).Warn("Broadcast message: meeting not found")
		return
	}

	// 统计要发送的客户端数量
	targetCount := 0
	for client := range clients {
		// If message has a target, only send to that client
		if message.To != "" && client.UserIDStr != message.To {
			continue
		}
		// 不发送给发送者自己
		if client.UserIDStr == message.From {
			continue
		}
		targetCount++
	}

	// 对于 mute 消息，记录详细日志
	if message.Type == "mute" {
		userID := message.Data["user_id"]
		muted := message.Data["muted"]
		byHost := message.Data["by_host"]
		logger.WithFields(map[string]interface{}{
			"meeting_id": message.MeetingID,
			"from_user": message.From,
			"target_user": userID,
			"muted": muted,
			"by_host": byHost,
			"target_count": targetCount,
		}).Info("Broadcasting mute message")
	}

	// 发送消息给所有目标客户端
	sentCount := 0
	failedCount := 0
	for client := range clients {
		// If message has a target, only send to that client
		if message.To != "" && client.UserIDStr != message.To {
			continue
		}

		// 对于聊天消息，不发送给发送者自己（避免重复）
		// 发送者已经在发送时本地添加了消息
		// 其他类型的消息（如状态更新）也不发送回发送者
		if client.UserIDStr == message.From {
			continue
		}

		select {
		case client.send <- message:
			sentCount++
		default:
			close(client.send)
			delete(clients, client)
			failedCount++
		}
	}

	// 对于 mute 消息，记录发送结果
	if message.Type == "mute" && (sentCount > 0 || failedCount > 0) {
		logger.WithFields(map[string]interface{}{
			"meeting_id": message.MeetingID,
			"message_type": message.Type,
			"sent_count": sentCount,
			"failed_count": failedCount,
		}).Info("Mute message broadcast completed")
	}
}

// GetMeetingClients returns all clients in a meeting
func (h *Hub) GetMeetingClients(meetingID string) []*Client {
	h.mu.RLock()
	defer h.mu.RUnlock()

	clients, ok := h.meetings[meetingID]
	if !ok {
		return []*Client{}
	}

	result := make([]*Client, 0, len(clients))
	for client := range clients {
		result = append(result, client)
	}
	return result
}

// GetClientMuteStatus returns the mute status of a user in a meeting
func (h *Hub) GetClientMuteStatus(meetingID string, userID int64) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()

	clients, ok := h.meetings[meetingID]
	if !ok {
		return false // Default to unmuted if not found
	}

	for client := range clients {
		if client.UserID == userID {
			return client.IsMuted
		}
	}
	return false // Default to unmuted if user not found
}

// GetClientMutedByHostStatus returns whether a user is muted by host in a meeting
func (h *Hub) GetClientMutedByHostStatus(meetingID string, userID int64) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()

	clients, ok := h.meetings[meetingID]
	if !ok {
		return false // Default to not muted by host if not found
	}

	for client := range clients {
		if client.UserID == userID {
			return client.IsMutedByHost
		}
	}
	return false // Default to not muted by host if user not found
}

// SetClientMuteStatus sets the mute status of a user in a meeting (host only)
// Returns true if successful, false if user not found or not authorized
func (h *Hub) SetClientMuteStatus(meetingID string, targetUserID int64, isMuted bool, hostUserID int64) bool {
	h.mu.Lock()
	defer h.mu.Unlock()

	clients, ok := h.meetings[meetingID]
	if !ok {
		return false
	}

	// Find target client
	var targetClient *Client
	for client := range clients {
		if client.UserID == targetUserID {
			targetClient = client
			break
		}
	}

	if targetClient == nil {
		return false
	}

	// Update mute status
	targetClient.IsMuted = isMuted
	targetClient.IsMutedByHost = isMuted // 如果被禁言，则 isMutedByHost 为 true；如果解除禁言，则为 false

	// Broadcast mute status change to all clients in the meeting
	muteMessage := &Message{
		Type:      "mute",
		From:      "server",
		MeetingID: meetingID,
		Data: map[string]interface{}{
			"user_id": targetClient.UserIDStr,
			"muted":   isMuted,
			"by_host": true, // Indicate this was set by host
		},
	}

	for client := range clients {
		select {
		case client.send <- muteMessage:
		default:
			close(client.send)
			delete(clients, client)
		}
	}

	return true
}

// RemoveParticipant removes a participant from the meeting (host only)
// Sends a kick message to the target participant and removes them from the meeting
func (h *Hub) RemoveParticipant(meetingID string, targetUserID int64, hostUserID int64) bool {
	h.mu.Lock()
	defer h.mu.Unlock()

	clients, ok := h.meetings[meetingID]
	if !ok {
		return false
	}

	// Find target client
	var targetClient *Client
	for client := range clients {
		if client.UserID == targetUserID {
			targetClient = client
			break
		}
	}

	if targetClient == nil {
		return false
	}

	// Send kick message to target participant
	kickMessage := &Message{
		Type:      "kick",
		From:      "server",
		To:        targetClient.UserIDStr,
		MeetingID: meetingID,
		Data: map[string]interface{}{
			"user_id": targetClient.UserIDStr,
			"reason":  "removed_by_host",
		},
	}

	// Send kick message to target client
	select {
	case targetClient.send <- kickMessage:
		// Close the connection after sending the message
		close(targetClient.send)
		delete(clients, targetClient)
	default:
		close(targetClient.send)
		delete(clients, targetClient)
	}

	// Broadcast leave notification to other clients
	leaveMessage := &Message{
		Type:      "leave",
		From:      "server",
		MeetingID: meetingID,
		Data: map[string]interface{}{
			"user_id":  targetClient.UserIDStr,
			"username": targetClient.Username,
			"nickname": targetClient.Username,
		},
	}

	for client := range clients {
		select {
		case client.send <- leaveMessage:
		default:
			close(client.send)
			delete(clients, client)
		}
	}

	if len(clients) == 0 {
		delete(h.meetings, meetingID)
	}

	logger.WithFields(map[string]interface{}{
		"user_id":   targetUserID,
		"meeting_id": meetingID,
		"remaining": len(clients),
	}).Info("Participant removed")

	return true
}

// BroadcastSystemMessage broadcasts a system message to all clients in a meeting
func (h *Hub) BroadcastSystemMessage(meetingUUID string, messageType string, data map[string]interface{}) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	clients, ok := h.meetings[meetingUUID]
	if !ok {
		return
	}

	message := &Message{
		Type:      messageType,
		From:      "server",
		MeetingID: meetingUUID,
		Data:      data,
	}

	for client := range clients {
		select {
		case client.send <- message:
		default:
			close(client.send)
			delete(clients, client)
		}
	}
}

