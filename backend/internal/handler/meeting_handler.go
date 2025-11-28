package handler

import (
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"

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
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User not authenticated"})
		return
	}

	var req struct {
		Title           string    `json:"title" binding:"required,max=200"`
		Description     string    `json:"description"`
		MaxParticipants int       `json:"max_participants"`
		StartTime       time.Time `json:"start_time"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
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
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"code":    200,
		"message": "Meeting created successfully",
		"data": gin.H{
			"id":           meeting.ID,
			"meeting_id":   meeting.MeetingID.String(),
			"title":        meeting.Title,
			"host_user_id": meeting.HostUserID,
		},
	})
}

// GetMeeting retrieves a meeting by ID
func (h *MeetingHandler) GetMeeting(c *gin.Context) {
	idStr := c.Param("id")
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid meeting ID"})
		return
	}

	meeting, err := h.meetingService.GetMeetingByID(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code":    200,
		"message": "success",
		"data": gin.H{
			"id":               meeting.ID,
			"meeting_id":       meeting.MeetingID.String(),
			"title":            meeting.Title,
			"description":      meeting.Description,
			"host_user_id":     meeting.HostUserID,
			"max_participants": meeting.MaxParticipants,
			"is_active":        meeting.IsActive,
		},
	})
}

// CreateInvitation creates a new invitation for a meeting
func (h *MeetingHandler) CreateInvitation(c *gin.Context) {
	userID := c.GetInt64("user_id")
	if userID == 0 {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User not authenticated"})
		return
	}

	idStr := c.Param("id")
	meetingID, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid meeting ID"})
		return
	}

	var req struct {
		MaxUses         int `json:"max_uses"`
		ExpirationHours int `json:"expiration_hours" binding:"required,min=1"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	invitation, err := h.meetingService.CreateInvitation(meetingID, req.MaxUses, req.ExpirationHours, userID)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"code":    200,
		"message": "Invitation created successfully",
		"data": gin.H{
			"invite_code": invitation.InviteCode,
			"max_uses":    invitation.MaxUses,
			"expires_at":  invitation.ExpiresAt,
		},
	})
}

// JoinMeeting adds user to a meeting using invitation code
func (h *MeetingHandler) JoinMeeting(c *gin.Context) {
	userID := c.GetInt64("user_id")
	if userID == 0 {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User not authenticated"})
		return
	}

	idStr := c.Param("id")
	meetingID, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid meeting ID"})
		return
	}

	var req struct {
		InviteCode string `json:"invite_code" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	invitation, err := h.meetingService.ValidateInvitation(req.InviteCode)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	if invitation.MeetingID != meetingID {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invitation does not match meeting"})
		return
	}

	participant, err := h.meetingService.JoinMeeting(meetingID, userID, "participant")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code":    200,
		"message": "Joined meeting successfully",
		"data": gin.H{
			"participant_id": participant.ID,
			"meeting_id":     participant.MeetingID,
			"join_time":      participant.JoinTime,
		},
	})
}

// GetMeetingParticipants retrieves all participants of a meeting
func (h *MeetingHandler) GetMeetingParticipants(c *gin.Context) {
	idStr := c.Param("id")
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid meeting ID"})
		return
	}

	participants, err := h.meetingService.GetMeetingParticipants(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code":    200,
		"message": "success",
		"data": gin.H{
			"participants": participants,
			"count":        len(participants),
		},
	})
}
