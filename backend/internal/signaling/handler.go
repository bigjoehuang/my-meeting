package signaling

import (
	"log"
	"net/http"
	"strconv"
	"strings"

	"github.com/gorilla/websocket"

	"meeting-app/internal/middleware"
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	CheckOrigin: func(r *http.Request) bool {
		// In production, check the origin properly
		return true
	},
}

// HandleWebSocket handles WebSocket connections for signaling
func HandleWebSocket(hub *Hub) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		// Extract token from query parameter or header
		token := r.URL.Query().Get("token")
		if token == "" {
			authHeader := r.Header.Get("Authorization")
			if strings.HasPrefix(authHeader, "Bearer ") {
				token = strings.TrimPrefix(authHeader, "Bearer ")
			}
		}

		if token == "" {
			http.Error(w, "Missing authentication token", http.StatusUnauthorized)
			return
		}

		// Validate token and get user info
		claims, err := middleware.GetClaimsFromToken(token)
		if err != nil {
			http.Error(w, "Invalid token", http.StatusUnauthorized)
			return
		}

		// Get meeting ID from query parameter
		meetingID := r.URL.Query().Get("meeting_id")
		if meetingID == "" {
			http.Error(w, "Missing meeting_id", http.StatusBadRequest)
			return
		}

		// Upgrade connection to WebSocket
		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			log.Printf("WebSocket upgrade error: %v", err)
			return
		}

		// Create client
		client := &Client{
			hub:       hub,
			conn:      conn,
			send:      make(chan *Message, 256),
			UserID:    claims.UserID,
			UserIDStr: strconv.FormatInt(claims.UserID, 10),
			MeetingID: meetingID,
			Username:  claims.Username,
		}

		// Register client (join notification is handled in hub.registerClient)
		client.hub.register <- client

		// Start client goroutines
		go client.writePump()
		go client.readPump()
	}
}

