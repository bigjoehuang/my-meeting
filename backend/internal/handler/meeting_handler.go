package handler

import (
	"fmt"
	"net/http"
	"os"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"

	"meeting-app/internal/config"
	"meeting-app/internal/errors"
	"meeting-app/internal/middleware"
	"meeting-app/internal/model"
	"meeting-app/internal/service"
	"meeting-app/internal/signaling"
)

// MeetingHandler handles meeting-related HTTP requests
type MeetingHandler struct {
	meetingService service.MeetingService
	chatService    service.ChatService
	userService    service.UserService
	signalingHub   *signaling.Hub
}

// NewMeetingHandler creates a new MeetingHandler instance
func NewMeetingHandler(meetingService service.MeetingService, chatService service.ChatService, userService service.UserService, signalingHub *signaling.Hub) *MeetingHandler {
	return &MeetingHandler{
		meetingService: meetingService,
		chatService:    chatService,
		userService:    userService,
		signalingHub:   signalingHub,
	}
}

// CreateMeeting creates a new meeting
func (h *MeetingHandler) CreateMeeting(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	var req struct {
		Title           string    `json:"title" binding:"required,max=200"`
		Description     string    `json:"description"`
		MaxParticipants int       `json:"max_participants"`
		StartTime       time.Time `json:"start_time"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed)
		return
	}

	// 如果 MaxParticipants 为 0，使用配置的默认值
	maxParticipants := req.MaxParticipants
	if maxParticipants <= 0 {
		cfg := config.GetConfig()
		maxParticipants = cfg.Meeting.MaxParticipants
		if maxParticipants <= 0 {
			maxParticipants = 100 // 如果配置也为 0，使用硬编码默认值
		}
	}

	meeting, err := h.meetingService.CreateMeeting(
		req.Title,
		req.Description,
		userID,
		maxParticipants,
		req.StartTime,
	)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "Meeting created successfully", gin.H{
		"id":           meeting.ID,
		"meeting_id":   meeting.MeetingID,
		"title":        meeting.Title,
		"host_user_id": meeting.HostUserID,
	})
}

// GetMeeting retrieves a meeting by ID
func (h *MeetingHandler) GetMeeting(c *gin.Context) {
	id, err := parseMeetingID(c)
	if err != nil {
		return
	}

	meeting, err := h.meetingService.GetMeetingByID(id)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"id":               meeting.ID,
		"meeting_id":       meeting.MeetingID,
		"title":            meeting.Title,
		"description":      meeting.Description,
		"host_user_id":     meeting.HostUserID,
		"max_participants": meeting.MaxParticipants,
		"is_active":        meeting.IsActive,
	})
}

// CreateInvitation creates a new invitation for a meeting
func (h *MeetingHandler) CreateInvitation(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	var req struct {
		MaxUses         int `json:"max_uses"`
		ExpirationHours int `json:"expiration_hours" binding:"required,min=1"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed)
		return
	}

	invitation, err := h.meetingService.CreateInvitation(meetingID, req.MaxUses, req.ExpirationHours, userID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "Invitation created successfully", gin.H{
		"invite_code":  invitation.InviteCode,
		"max_uses":     invitation.MaxUses,
		"current_uses": invitation.UsedCount,
		"expires_at":   invitation.ExpiresAt.Format(time.RFC3339),
	})
}

// JoinMeeting adds user to a meeting using invitation code
// Now only requires invite code, no meeting ID needed
// In dev environment, meeting ID can be used directly as invite code for testing
func (h *MeetingHandler) JoinMeeting(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	var req struct {
		InviteCode string `json:"invite_code" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed)
		return
	}

	var meetingID int64
	var meeting *model.Meeting
	var err error

	// 在 dev 环境下，如果邀请码是纯数字，尝试将其作为会议 ID 使用
	// 获取环境变量（MEETING_ENV 或 APP_ENV，默认为 "dev"）
	env := os.Getenv("MEETING_ENV")
	if env == "" {
		env = os.Getenv("APP_ENV")
	}
	if env == "" {
		env = "dev" // 默认开发环境
	}
	if env == "dev" {
		// 尝试将邀请码解析为会议 ID
		if parsedID, parseErr := strconv.ParseInt(req.InviteCode, 10, 64); parseErr == nil {
			// 验证会议是否存在且活跃
			if testMeeting, testErr := h.meetingService.GetMeetingByID(parsedID); testErr == nil && testMeeting != nil && testMeeting.IsActive {
				// 在 dev 环境下，直接使用会议 ID
				meetingID = parsedID
				meeting = testMeeting
			}
		}
	}

	// 如果不是 dev 环境，或者 dev 环境下解析失败，则按正常流程验证邀请码
	if meeting == nil {
		// Validate invitation and get meeting ID from it
		invitation, err := h.meetingService.ValidateInvitation(req.InviteCode)
		if err != nil {
			middleware.ErrorResponse(c, err)
			return
		}

		// Get meeting information
		meeting, err = h.meetingService.GetMeetingByID(invitation.MeetingID)
		if err != nil {
			middleware.ErrorResponse(c, err)
			return
		}
		meetingID = invitation.MeetingID

		// Increment invitation usage count (only for real invitations, not dev mode)
		if err := h.meetingService.IncrementInviteUsage(req.InviteCode); err != nil {
			// Log error but don't fail the join operation
			// The usage count increment is not critical for joining
		}
	} else {
		// Dev mode: using meeting ID directly, skip invitation validation
		meetingID = meeting.ID
	}

	// Join the meeting
	participant, err := h.meetingService.JoinMeeting(meetingID, userID, "participant")
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// Get user information for system message
	user, err := h.userService.GetUserByID(userID)
	if err == nil {
		// Send system message: user joined
		username := getUserDisplayName(user)
		// Save system message to database
		_, _ = h.chatService.SendMessage(meetingID, 0, "system", fmt.Sprintf("%s 加入了会议", username))

		// Broadcast system message via WebSocket
		if h.signalingHub != nil {
			h.signalingHub.BroadcastSystemMessage(meeting.MeetingID, "join", map[string]interface{}{
				"user_id":  strconv.FormatInt(userID, 10),
				"username": user.Username,
				"nickname": username,
			})
		}
	}

	// Increment invitation usage count
	if err := h.meetingService.IncrementInviteUsage(req.InviteCode); err != nil {
		// Log error but don't fail the join operation
		// The usage count increment is not critical for joining
	}

	middleware.SuccessResponse(c, http.StatusOK, "Joined meeting successfully", gin.H{
		"participant_id": participant.ID,
		"meeting_id":     participant.MeetingID,
		"meeting_uuid":   meeting.MeetingID,
		"meeting_title":  meeting.Title,
		"join_time":      participant.JoinTime,
	})
}

// LeaveMeeting handles user leaving a meeting
func (h *MeetingHandler) LeaveMeeting(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	var req struct {
		MeetingID int64 `json:"meeting_id" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeValidationFailed)
		return
	}

	// Get meeting information for WebSocket broadcast
	meeting, err := h.meetingService.GetMeetingByID(req.MeetingID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// 检查用户是否是主持人，如果是主持人，必须先结束会议
	if meeting.HostUserID == userID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeHostMustEndMeeting)
		return
	}

	// Get user information before leaving
	user, err := h.userService.GetUserByID(userID)
	if err == nil {
		username := getUserDisplayName(user)
		// Save system message to database
		_, _ = h.chatService.SendMessage(req.MeetingID, 0, "system", fmt.Sprintf("%s 离开了会议", username))

		// Broadcast system message via WebSocket
		if h.signalingHub != nil {
			h.signalingHub.BroadcastSystemMessage(meeting.MeetingID, "leave", map[string]interface{}{
				"user_id":  strconv.FormatInt(userID, 10),
				"username": user.Username,
				"nickname": username,
			})
		}
	}

	// Leave the meeting
	err = h.meetingService.LeaveMeetingByUserID(req.MeetingID, userID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "Left meeting successfully", gin.H{
		"message": "Successfully left the meeting",
	})
}

// GetMeetingParticipants retrieves all participants of a meeting
func (h *MeetingHandler) GetMeetingParticipants(c *gin.Context) {
	id, err := parseMeetingID(c)
	if err != nil {
		return
	}

	// Get meeting to get meeting UUID
	meeting, err := h.meetingService.GetMeetingByID(id)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	meetingUUID := meeting.MeetingID

	// Get participants with mute status from signaling hub
	// 传递 meetingUUID 避免 service 层重复查询
	participants, err := h.meetingService.GetMeetingParticipantsWithUsersAndMuteStatus(
		id,
		func(_ string, userID int64) bool {
			return h.signalingHub.GetClientMuteStatus(meetingUUID, userID)
		},
		func(_ string, userID int64) bool {
			return h.signalingHub.GetClientMutedByHostStatus(meetingUUID, userID)
		},
		meetingUUID, // 传递 meetingUUID，避免重复查询
	)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"participants": participants,
		"count":        len(participants),
	})
}

// GetUserActiveMeeting retrieves the active meeting that the current user is in
func (h *MeetingHandler) GetUserActiveMeeting(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	meeting, err := h.meetingService.GetUserActiveMeeting(userID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	if meeting == nil {
		middleware.SuccessResponse(c, http.StatusOK, "User is not in any active meeting", nil)
		return
	}

	// 判断用户是否是主持人
	isHost := meeting.HostUserID == userID

	middleware.SuccessResponse(c, http.StatusOK, "success", gin.H{
		"id":           meeting.ID,
		"meeting_id":   meeting.MeetingID,
		"title":        meeting.Title,
		"description":  meeting.Description,
		"host_user_id": meeting.HostUserID,
		"is_active":    meeting.IsActive,
		"is_host":      isHost,
	})
}

// EndMeeting ends a meeting (only host can do this)
func (h *MeetingHandler) EndMeeting(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	userID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	// Get meeting to check if user is host
	meeting, err := h.meetingService.GetMeetingByID(meetingID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// Check if user is the host
	if meeting.HostUserID != userID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeNotHost)
		return
	}

	// End the meeting
	if err := h.meetingService.EndMeeting(meetingID, userID); err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// Send system message: meeting ended
	if h.chatService != nil {
		_, _ = h.chatService.SendMessage(meetingID, 0, "system", "会议已结束")
	}

	// Broadcast system message via WebSocket
	if h.signalingHub != nil {
		h.signalingHub.BroadcastSystemMessage(meeting.MeetingID, "meeting_ended", map[string]interface{}{
			"message": "会议已结束",
		})
	}

	middleware.SuccessResponse(c, http.StatusOK, "Meeting ended successfully", gin.H{
		"message": "Meeting ended successfully",
	})
}

// ControlParticipantMute controls a participant's microphone (host only)
func (h *MeetingHandler) ControlParticipantMute(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	hostUserID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	// Get meeting to check if user is host and get meeting UUID
	meeting, err := h.meetingService.GetMeetingByID(meetingID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// Check if user is the host
	if meeting.HostUserID != hostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeNotHost)
		return
	}

	var req struct {
		UserID  int64 `json:"user_id" binding:"required"`
		IsMuted *bool `json:"is_muted" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		// 记录详细的验证错误信息
		fmt.Printf("❌ [ControlParticipantMute] JSON 绑定失败: %v\n", err)
		middleware.ErrorResponseWithDetails(c, errors.ErrCodeValidationFailed, err.Error())
		return
	}

	// Cannot mute yourself
	if req.UserID == hostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeCannotModifySelf)
		return
	}

	// 解引用指针（已经通过 binding:"required" 验证，所以不会是 nil）
	isMuted := *req.IsMuted

	// Set mute status via signaling hub
	success := h.signalingHub.SetClientMuteStatus(meeting.MeetingID, req.UserID, isMuted, hostUserID)
	if !success {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeParticipantNotFound)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "Microphone status updated successfully", gin.H{
		"user_id":  req.UserID,
		"is_muted": isMuted,
	})
}

// RemoveParticipant removes a participant from the meeting (host only)
func (h *MeetingHandler) RemoveParticipant(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	hostUserID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	// Get meeting to check if user is host and get meeting UUID
	meeting, err := h.meetingService.GetMeetingByID(meetingID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// Check if user is the host
	if meeting.HostUserID != hostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeNotHost)
		return
	}

	var req struct {
		UserID int64 `json:"user_id" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		// 记录详细的验证错误信息
		fmt.Printf("❌ [RemoveParticipant] JSON 绑定失败: %v\n", err)
		middleware.ErrorResponseWithDetails(c, errors.ErrCodeValidationFailed, err.Error())
		return
	}

	// Cannot remove yourself
	if req.UserID == hostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeCannotModifySelf)
		return
	}

	// Remove participant via signaling hub (sends kick message)
	success := h.signalingHub.RemoveParticipant(meeting.MeetingID, req.UserID, hostUserID)
	if !success {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeParticipantNotFound)
		return
	}

	// Also remove from database with reason (removed by host)
	err = h.meetingService.LeaveMeetingByUserIDWithReason(meetingID, req.UserID, true)
	if err != nil {
		// Log error but don't fail the request since WebSocket message was sent
		// Note: Error is logged but request succeeds since WebSocket message was sent
		_ = err // Suppress unused variable warning
	}

	middleware.SuccessResponse(c, http.StatusOK, "Participant removed successfully", gin.H{
		"user_id": req.UserID,
	})
}

// TransferHost 转交主持人身份（仅当前主持人）
func (h *MeetingHandler) TransferHost(c *gin.Context) {
	if !requireAuth(c) {
		return
	}
	currentHostUserID := getUserID(c)

	meetingID, err := parseMeetingID(c)
	if err != nil {
		return
	}

	// 获取会议信息以验证权限
	meeting, err := h.meetingService.GetMeetingByID(meetingID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// 验证当前用户是主持人
	if meeting.HostUserID != currentHostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeNotHost)
		return
	}

	var req struct {
		NewHostUserID int64 `json:"new_host_user_id" binding:"required"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		// 记录详细的验证错误信息
		fmt.Printf("❌ [TransferHost] JSON 绑定失败: %v\n", err)
		middleware.ErrorResponseWithDetails(c, errors.ErrCodeValidationFailed, err.Error())
		return
	}

	// 不能转交给自己
	if req.NewHostUserID == currentHostUserID {
		middleware.ErrorResponseWithCode(c, errors.ErrCodeCannotModifySelf)
		return
	}

	// 执行转交
	err = h.meetingService.TransferHost(meetingID, currentHostUserID, req.NewHostUserID)
	if err != nil {
		middleware.ErrorResponse(c, err)
		return
	}

	// 通过WebSocket广播转交消息
	h.signalingHub.BroadcastSystemMessage(
		meeting.MeetingID,
		"host_transferred",
		map[string]interface{}{
			"old_host_user_id": currentHostUserID,
			"new_host_user_id": req.NewHostUserID,
		},
	)

	middleware.SuccessResponse(c, http.StatusOK, "主持人身份转交成功", gin.H{
		"old_host_user_id": currentHostUserID,
		"new_host_user_id": req.NewHostUserID,
	})
}
