package handler

import (
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"

	"meeting-app/internal/middleware"
	"meeting-app/internal/service"
)

// MeetingHandler handles meeting-related HTTP requests
type MeetingHandler struct {
	meetingService service.MeetingService
}

// NewMeetingHandler creates a new MeetingHandler instance
func NewMeetingHandler(meetingService service.MeetingService) *MeetingHandler {
	return &MeetingHandler{
		meetingService: meetingService,
	}
}

// CreateMeeting creates a new meeting
func (h *MeetingHandler) CreateMeeting(c *gin.Context) {
	userID := c.GetInt64("user_id")
	if userID == 0 {
		middleware.ErrorResponseJSON(c, http.StatusUnauthorized, "User not authenticated", nil)
		return
	}

	var req struct {
		Title           string    `json:"title" binding:"required,max=200"`
		Description     string    `json:"description"`
		MaxParticipants int       `json:"max_participants"`
		StartTime       time.Time `json:"start_time"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	meeting, err := h.meetingService.CreateMeeting(
		req.Title,
		req.Description,
		userID,
		req.MaxParticipants,
		req.StartTime,
	)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to create meeting", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "Meeting created successfully", gin.H{
		"id":           meeting.ID,
		"meeting_id":   meeting.MeetingID.String(),
		"title":        meeting.Title,
		"host_user_id": meeting.HostUserID,
	})
}

// GetMeeting retrieves a meeting by ID
func (h *MeetingHandler) GetMeeting(c *gin.Context) {
	idStr := c.Param("id")
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid meeting ID", err)
		return
	}

	meeting, err := h.meetingService.GetMeetingByID(id)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "Meeting not found", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"id":               meeting.ID,
		"meeting_id":       meeting.MeetingID.String(),
		"title":            meeting.Title,
		"description":      meeting.Description,
		"host_user_id":     meeting.HostUserID,
		"max_participants": meeting.MaxParticipants,
		"is_active":        meeting.IsActive,
	})
}

// CreateInvitation creates a new invitation for a meeting
func (h *MeetingHandler) CreateInvitation(c *gin.Context) {
	userID := c.GetInt64("user_id")
	if userID == 0 {
		middleware.ErrorResponseJSON(c, http.StatusUnauthorized, "User not authenticated", nil)
		return
	}

	idStr := c.Param("id")
	meetingID, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid meeting ID", err)
		return
	}

	var req struct {
		MaxUses         int `json:"max_uses"`
		ExpirationHours int `json:"expiration_hours" binding:"required,min=1"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	invitation, err := h.meetingService.CreateInvitation(meetingID, req.MaxUses, req.ExpirationHours, userID)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to create invitation", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "Invitation created successfully", gin.H{
		"invite_code": invitation.InviteCode,
		"max_uses":    invitation.MaxUses,
		"current_uses": invitation.UsedCount,
		"expires_at":  invitation.ExpiresAt.Format(time.RFC3339),
	})
}

// JoinMeeting adds user to a meeting using invitation code
func (h *MeetingHandler) JoinMeeting(c *gin.Context) {
	userID := c.GetInt64("user_id")
	if userID == 0 {
		middleware.ErrorResponseJSON(c, http.StatusUnauthorized, "User not authenticated", nil)
		return
	}

	idStr := c.Param("id")
	meetingID, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid meeting ID", err)
		return
	}

	var req struct {
		InviteCode string `json:"invite_code" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	invitation, err := h.meetingService.ValidateInvitation(req.InviteCode)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid invitation code", err)
		return
	}

	if invitation.MeetingID != meetingID {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invitation does not match meeting", nil)
		return
	}

	participant, err := h.meetingService.JoinMeeting(meetingID, userID, "participant")
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Failed to join meeting", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "Joined meeting successfully", gin.H{
		"participant_id": participant.ID,
		"meeting_id":     participant.MeetingID,
		"join_time":      participant.JoinTime,
	})
}

// GetMeetingParticipants retrieves all participants of a meeting
func (h *MeetingHandler) GetMeetingParticipants(c *gin.Context) {
	idStr := c.Param("id")
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid meeting ID", err)
		return
	}

	participants, err := h.meetingService.GetMeetingParticipants(id)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "Failed to get participants", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"participants": participants,
		"count":        len(participants),
	})
}
