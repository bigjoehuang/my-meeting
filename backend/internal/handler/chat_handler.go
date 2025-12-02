package handler

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"

	"meeting-app/internal/middleware"
	"meeting-app/internal/service"
)

// ChatHandler handles chat-related HTTP requests
type ChatHandler struct {
	chatService service.ChatService
}

// NewChatHandler creates a new ChatHandler instance
func NewChatHandler(chatService service.ChatService) *ChatHandler {
	return &ChatHandler{
		chatService: chatService,
	}
}

// SendMessage sends a new chat message
func (h *ChatHandler) SendMessage(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	var req struct {
		MessageType string `json:"message_type" binding:"required"`
		Content     string `json:"content" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	message, err := h.chatService.SendMessage(meetingID, userID, req.MessageType, req.Content)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to send message", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "Message sent successfully", gin.H{
		"id":             message.ID,
		"meeting_id":     message.MeetingID,
		"sender_user_id": message.SenderUserID,
		"message_type":   message.MessageType,
		"content":        message.Content,
		"sent_at":        message.SentAt,
	})
}

// GetMessages retrieves chat messages from a meeting
func (h *ChatHandler) GetMessages(c *gin.Context) {
	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	limit := 50
	if l := c.Query("limit"); l != "" {
		if parsed, err := strconv.Atoi(l); err == nil && parsed > 0 && parsed <= 100 {
			limit = parsed
		}
	}

	beforeID := int64(0)
	if b := c.Query("before_id"); b != "" {
		if parsed, err := strconv.ParseInt(b, 10, 64); err == nil {
			beforeID = parsed
		}
	}

	messages, err := h.chatService.GetMessages(meetingID, limit, beforeID)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "Failed to get messages", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"messages": messages,
		"count":    len(messages),
	})
}

// DeleteMessage deletes a message
func (h *ChatHandler) DeleteMessage(c *gin.Context) {
	if !requireAuth(c) {
		return
	}

	messageID, err := parseIDParam(c, "messageId")
	if err != nil {
		return
	}

	if err := h.chatService.DeleteMessage(messageID); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to delete message", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "Message deleted successfully", nil)
}

// RecordingHandler handles recording-related HTTP requests
type RecordingHandler struct {
	recordingService service.RecordingService
}

// NewRecordingHandler creates a new RecordingHandler instance
func NewRecordingHandler(recordingService service.RecordingService) *RecordingHandler {
	return &RecordingHandler{
		recordingService: recordingService,
	}
}

// GetRecordings retrieves all recordings for a meeting
func (h *RecordingHandler) GetRecordings(c *gin.Context) {
	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	recordings, err := h.recordingService.GetRecordings(meetingID)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "Failed to get recordings", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"recordings": recordings,
		"count":      len(recordings),
	})
}

// GetRecording retrieves a recording by ID
func (h *RecordingHandler) GetRecording(c *gin.Context) {
	id, err := parseIDParam(c, "recordingId")
	if err != nil {
		return
	}

	recording, err := h.recordingService.GetRecordingByID(id)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "Recording not found", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", recording)
}
