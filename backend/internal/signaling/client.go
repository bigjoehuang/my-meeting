package signaling

import (
	"encoding/json"
	"log"
	"time"

	"github.com/gorilla/websocket"

	"meeting-app/internal/sfu"
)

const (
	// Time allowed to write a message to the peer
	writeWait = 10 * time.Second

	// Time allowed to read the next pong message from the peer
	pongWait = 60 * time.Second

	// Send pings to peer with this period (must be less than pongWait)
	pingPeriod = (pongWait * 9) / 10

	// Maximum message size allowed from peer
	maxMessageSize = 512 * 1024 // 512KB
)

// Client is a middleman between the websocket connection and the hub
type Client struct {
	hub *Hub

	// The websocket connection
	conn *websocket.Conn

	// Buffered channel of outbound messages
	send chan *Message

	// User information
	UserID    int64
	UserIDStr string
	MeetingID string
	Username  string

	// WebRTC peer connection
	peer *sfu.Peer

	// Media state (real-time, not persisted)
	IsMuted         bool // 麦克风状态
	IsVideoOn       bool // 视频状态
	IsMutedByHost   bool // 是否被主持人禁言
	IsSharingScreen bool // 屏幕共享状态
}

// Message represents a signaling message
type Message struct {
	Type      string                 `json:"type"`
	From      string                 `json:"from"`
	To        string                 `json:"to,omitempty"`
	MeetingID string                 `json:"meeting_id,omitempty"`
	Data      map[string]interface{} `json:"data"`
}

// readPump pumps messages from the websocket connection to the hub
func (c *Client) readPump() {
	defer func() {
		// Clean up peer connection
		if c.peer != nil {
			c.hub.GetSFU().RemovePeer(c.MeetingID, c.peer.ID)
			c.peer.Close()
		}
		c.hub.unregister <- c
		c.conn.Close()
	}()

	c.conn.SetReadDeadline(time.Now().Add(pongWait))
	c.conn.SetReadLimit(maxMessageSize)
	c.conn.SetPongHandler(func(string) error {
		c.conn.SetReadDeadline(time.Now().Add(pongWait))
		return nil
	})

	for {
		_, rawMessage, err := c.conn.ReadMessage()
		if err != nil {
			if websocket.IsUnexpectedCloseError(err, websocket.CloseGoingAway, websocket.CloseAbnormalClosure) {
				log.Printf("WebSocket error: %v", err)
			}
			break
		}

		var message Message
		if err := json.Unmarshal(rawMessage, &message); err != nil {
			log.Printf("Error unmarshaling message: %v", err)
			continue
		}

		// Set message metadata
		message.From = c.UserIDStr
		message.MeetingID = c.MeetingID

		// Handle different message types
		c.handleMessage(&message)
	}
}

// writePump pumps messages from the hub to the websocket connection
func (c *Client) writePump() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		c.conn.Close()
	}()

	for {
		select {
		case message, ok := <-c.send:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}

			if err := c.conn.WriteJSON(message); err != nil {
				log.Printf("Error writing message: %v", err)
				return
			}

		case <-ticker.C:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

// handleMessage, handleChatMessage, handleOffer, handleAnswer, handleCandidate
// 已移至 message_handler.go

// SendMessage sends a message to the client
func (c *Client) SendMessage(message *Message) {
	select {
	case c.send <- message:
	default:
		close(c.send)
	}
}

// sendSignalStrengthToHost 将信号强度信息发送给主持人
// 主持人可以看到所有参与者的信号强度
func (c *Client) sendSignalStrengthToHost(signalStrength int) {
	// 获取会议信息以找到主持人
	meeting, err := c.hub.meetingService.GetMeetingByMeetingID(c.MeetingID)
	if err != nil || meeting == nil {
		return
	}

	// 如果当前用户就是主持人，不需要发送（主持人会收到自己的信号强度）
	if meeting.HostUserID == c.UserID {
		return
	}

	// 找到主持人客户端
	clients := c.hub.GetMeetingClients(c.MeetingID)
	for _, client := range clients {
		if client.UserID == meeting.HostUserID {
			// 发送信号强度给主持人
			signalMsg := &Message{
				Type:      "signal_strength",
				From:      "server",
				To:        client.UserIDStr,
				MeetingID: c.MeetingID,
				Data: map[string]interface{}{
					"user_id":         c.UserIDStr,
					"signal_strength": signalStrength,
				},
			}
			// log.Printf("📶 [信号强度] 发送用户 %s 的信号强度 %d 给主持人 %s",
			// c.UserIDStr, signalStrength, client.UserIDStr)

			client.SendMessage(signalMsg)
			break
		}
	}
}
