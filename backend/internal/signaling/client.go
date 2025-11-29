package signaling

import (
	"encoding/json"
	"log"
	"time"

	"github.com/gorilla/websocket"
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
}

// Message represents a signaling message
type Message struct {
	Type     string                 `json:"type"`
	From     string                 `json:"from"`
	To       string                 `json:"to,omitempty"`
	MeetingID string                `json:"meeting_id,omitempty"`
	Data     map[string]interface{} `json:"data"`
}

// readPump pumps messages from the websocket connection to the hub
func (c *Client) readPump() {
	defer func() {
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

// handleMessage handles incoming messages
func (c *Client) handleMessage(message *Message) {
	switch message.Type {
	case "offer", "answer", "candidate":
		// Forward WebRTC signaling messages
		c.hub.broadcast <- message

	case "mute", "video", "screen_share":
		// Broadcast status changes
		c.hub.broadcast <- message

	case "chat":
		// Broadcast chat messages
		c.hub.broadcast <- message

	default:
		log.Printf("Unknown message type: %s", message.Type)
	}
}

// SendMessage sends a message to the client
func (c *Client) SendMessage(message *Message) {
	select {
	case c.send <- message:
	default:
		close(c.send)
	}
}

