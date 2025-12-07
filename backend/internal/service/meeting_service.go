package service

import (
	"fmt"
	"time"

	"github.com/google/uuid"

	"meeting-app/internal/model"
	"meeting-app/internal/repository"
)

// ParticipantInfo contains participant information with user details
type ParticipantInfo struct {
	UserID        int64     `json:"user_id"`
	Username      string    `json:"username"`
	Nickname      string    `json:"nickname"`
	Role          string    `json:"role"`
	JoinTime      time.Time `json:"join_time"`
	IsMuted       bool      `json:"is_muted"`        // 麦克风状态（实时，不存储在数据库）
	IsMutedByHost bool      `json:"is_muted_by_host"` // 是否被主持人禁言（实时，不存储在数据库）
}

// MeetingService defines the interface for meeting business logic
type MeetingService interface {
	CreateMeeting(title, description string, hostUserID int64, maxParticipants int, startTime time.Time) (*model.Meeting, error)
	GetMeetingByID(id int64) (*model.Meeting, error)
	GetMeetingByMeetingID(meetingID string) (*model.Meeting, error)
	UpdateMeeting(id int64, title, description string) (*model.Meeting, error)
	EndMeeting(meetingID int64, userID int64) error
	DeleteMeeting(id int64) error

	// 邀请码相关方法（内部委托给 InvitationService，保持接口兼容性）
	CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error)
	GetInvitationByCode(code string) (*model.Invitation, error)
	ValidateInvitation(code string) (*model.Invitation, error)
	RevokeInvitation(code string) error
	IncrementInviteUsage(code string) error

	JoinMeeting(meetingID int64, userID int64, role string) (*model.MeetingParticipant, error)
	GetUserActiveMeeting(userID int64) (*model.Meeting, error)
	LeaveMeeting(participantID int64) error
	LeaveMeetingByUserID(meetingID int64, userID int64) error
	LeaveMeetingByUserIDWithReason(meetingID int64, userID int64, removedByHost bool) error
	GetMeetingParticipants(meetingID int64) ([]*model.MeetingParticipant, error)
	GetMeetingParticipantsWithUsers(meetingID int64) ([]*ParticipantInfo, error)
	GetMeetingParticipantsWithUsersAndMuteStatus(meetingID int64, getMuteStatus func(meetingUUID string, userID int64) bool, getMutedByHostStatus func(meetingUUID string, userID int64) bool, meetingUUID ...string) ([]*ParticipantInfo, error)
	GetParticipantByID(id int64) (*model.MeetingParticipant, error)
	TransferHost(meetingID int64, currentHostUserID int64, newHostUserID int64) error
}

// meetingService implements MeetingService interface
type meetingService struct {
	meetingRepo      repository.MeetingRepository
	userRepo         repository.UserRepository
	invitationService InvitationService
}

// NewMeetingService creates a new instance of MeetingService
func NewMeetingService(meetingRepo repository.MeetingRepository, userRepo repository.UserRepository) MeetingService {
	service := &meetingService{
		meetingRepo: meetingRepo,
		userRepo:    userRepo,
	}
	// 创建 InvitationService
	service.invitationService = NewInvitationService(meetingRepo)
	return service
}

// CreateMeeting creates a new meeting
func (s *meetingService) CreateMeeting(title, description string, hostUserID int64, maxParticipants int, startTime time.Time) (*model.Meeting, error) {
	if title == "" {
		return nil, fmt.Errorf("meeting title cannot be empty")
	}

	if hostUserID <= 0 {
		return nil, fmt.Errorf("invalid host user id")
	}

	_, err := s.userRepo.GetByID(hostUserID)
	if err != nil {
		return nil, err
	}

	meeting := &model.Meeting{
		Title:           title,
		Description:     description,
		HostUserID:      hostUserID,
		MaxParticipants: maxParticipants,
		StartTime:       startTime,
		IsActive:        true,
	}
	// 设置MeetingID为UUID字符串
	meeting.SetMeetingIDUUID(uuid.New())

	// 检查用户是否已在其他会议中
	existingParticipant, err := s.meetingRepo.GetActiveParticipantByUserID(hostUserID)
	if err != nil {
		return nil, fmt.Errorf("failed to check existing participation: %w", err)
	}
	if existingParticipant != nil {
		// 用户已在其他会议中，返回错误，让前端提示用户确认离开
		return nil, fmt.Errorf("user is already in another meeting")
	}

	if err := s.meetingRepo.CreateMeeting(meeting); err != nil {
		return nil, fmt.Errorf("failed to create meeting: %w", err)
	}

	// 自动将创建者添加为参与者，角色为 "host"（主持人）
	participant := &model.MeetingParticipant{
		MeetingID: meeting.ID,
		UserID:    hostUserID,
		Role:      "host",
		IsActive:  true,
	}
	if err := s.meetingRepo.AddParticipant(participant); err != nil {
		// 如果添加参与者失败，记录错误但不影响会议创建
		// 因为会议已经创建成功，参与者可以在后续加入
		// 这里可以选择记录日志或返回错误，根据业务需求决定
		// 为了不影响用户体验，我们只记录错误，不返回错误
	}

	return meeting, nil
}

// GetMeetingByID retrieves a meeting by ID
func (s *meetingService) GetMeetingByID(id int64) (*model.Meeting, error) {
	if id <= 0 {
		return nil, fmt.Errorf("invalid meeting id")
	}

	meeting, err := s.meetingRepo.GetMeetingByID(id)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
	}

	return meeting, nil
}

// GetMeetingByMeetingID retrieves a meeting by meeting UUID
func (s *meetingService) GetMeetingByMeetingID(meetingID string) (*model.Meeting, error) {
	if meetingID == "" {
		return nil, fmt.Errorf("invalid meeting id")
	}

	meeting, err := s.meetingRepo.GetMeetingByMeetingID(meetingID)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
	}

	return meeting, nil
}

// UpdateMeeting updates a meeting's information
func (s *meetingService) UpdateMeeting(id int64, title, description string) (*model.Meeting, error) {
	meeting, err := s.GetMeetingByID(id)
	if err != nil {
		return nil, err
	}

	if title != "" {
		meeting.Title = title
	}
	meeting.Description = description

	if err := s.meetingRepo.UpdateMeeting(meeting); err != nil {
		return nil, fmt.Errorf("failed to update meeting: %w", err)
	}

	return meeting, nil
}

// EndMeeting ends an active meeting
// Only the host can end a meeting
func (s *meetingService) EndMeeting(meetingID int64, userID int64) error {
	meeting, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return err
	}

	if !meeting.IsActive {
		return fmt.Errorf("meeting is not active")
	}

	// 检查用户是否是主持人
	if meeting.HostUserID != userID {
		return fmt.Errorf("only the host can end the meeting")
	}

	// 结束会议（标记为不活跃，设置结束时间）
	if err := s.meetingRepo.EndMeeting(meetingID); err != nil {
		return fmt.Errorf("failed to end meeting: %w", err)
	}

	// 获取所有活跃参与者，标记为离开
	participants, err := s.GetMeetingParticipants(meetingID)
	if err != nil {
		// 记录错误但不影响会议结束
		return nil
	}

	// 将所有参与者标记为离开
	// 使用 LeaveMeetingByUserID 方法，它会自动设置 LeaveTime
	for _, participant := range participants {
		if participant.IsActive {
			if err := s.LeaveMeetingByUserID(meetingID, participant.UserID); err != nil {
				// 记录错误但不影响会议结束
			}
		}
	}

	return nil
}

// DeleteMeeting deletes a meeting
func (s *meetingService) DeleteMeeting(id int64) error {
	meeting, err := s.GetMeetingByID(id)
	if err != nil {
		return err
	}

	return s.meetingRepo.DeleteMeeting(meeting.ID)
}

// CreateInvitation creates a new invitation for a meeting
// 委托给 InvitationService
func (s *meetingService) CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error) {
	return s.invitationService.CreateInvitation(meetingID, maxUses, expirationHours, createdBy)
}

// GetInvitationByCode retrieves an invitation by code
// 委托给 InvitationService
func (s *meetingService) GetInvitationByCode(code string) (*model.Invitation, error) {
	return s.invitationService.GetInvitationByCode(code)
}

// ValidateInvitation validates if an invitation is still usable
// 委托给 InvitationService
func (s *meetingService) ValidateInvitation(code string) (*model.Invitation, error) {
	return s.invitationService.ValidateInvitation(code)
}

// RevokeInvitation revokes an invitation
// 委托给 InvitationService
func (s *meetingService) RevokeInvitation(code string) error {
	return s.invitationService.RevokeInvitation(code)
}

// IncrementInviteUsage increments the usage count of an invitation
// 委托给 InvitationService
func (s *meetingService) IncrementInviteUsage(code string) error {
	return s.invitationService.IncrementInviteUsage(code)
}

// JoinMeeting adds a user to a meeting
// If user is already in another meeting, automatically leaves the previous meeting first
func (s *meetingService) JoinMeeting(meetingID int64, userID int64, role string) (*model.MeetingParticipant, error) {
	meeting, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	if !meeting.IsActive {
		return nil, ErrMeetingNotActive
	}

	_, err = s.userRepo.GetByID(userID)
	if err != nil {
		return nil, err
	}

	// Check if user was previously removed from this meeting
	// Only users removed by host cannot rejoin; users who left voluntarily can rejoin
	previousParticipant, err := s.meetingRepo.GetParticipantByMeetingIDAndUserID(meeting.ID, userID)
	if err != nil {
		return nil, fmt.Errorf("failed to check previous participation: %w", err)
	}
	if previousParticipant != nil && !previousParticipant.IsActive && previousParticipant.RemovedByHost {
		// User was previously removed by host from this meeting, cannot rejoin
		return nil, ErrUserRemovedFromMeeting
	}

	// Check if user is already in this meeting (active)
	existingParticipant, err := s.meetingRepo.GetActiveParticipantByUserID(userID)
	if err != nil {
		return nil, fmt.Errorf("failed to check existing participation: %w", err)
	}

	// If user is already in this meeting, remove the old participant record first
	// This allows the same user to join from a new device (the old device will be disconnected via WebSocket)
	if existingParticipant != nil && existingParticipant.MeetingID == meeting.ID {
		// 移除旧的参与者记录，允许新设备加入
		if err := s.meetingRepo.RemoveParticipant(existingParticipant.ID); err != nil {
			return nil, fmt.Errorf("failed to remove old participant: %w", err)
		}
		// 继续创建新的参与者记录
	}

	// Check if user is already in another active meeting (excluding current meeting)
	otherParticipant, err := s.meetingRepo.GetActiveParticipantByUserIDExcludingMeeting(userID, meeting.ID)
	if err != nil {
		return nil, fmt.Errorf("failed to check existing participation: %w", err)
	}

	// If user is already in a different meeting, return error to let frontend handle confirmation
	if otherParticipant != nil {
		return nil, fmt.Errorf("user is already in another meeting")
	}

	participants, err := s.GetMeetingParticipants(meetingID)
	if err != nil {
		return nil, err
	}

	if meeting.MaxParticipants > 0 && len(participants) >= meeting.MaxParticipants {
		return nil, fmt.Errorf("meeting has reached maximum participants")
	}

	participant := &model.MeetingParticipant{
		MeetingID: meeting.ID,
		UserID:    userID,
		Role:      role,
		IsActive:  true,
	}

	if err := s.meetingRepo.AddParticipant(participant); err != nil {
		return nil, fmt.Errorf("failed to join meeting: %w", err)
	}

	return participant, nil
}

// GetUserActiveMeeting retrieves the active meeting that a user is currently in
// Returns the meeting if user is in an active meeting, nil if not in any meeting
func (s *meetingService) GetUserActiveMeeting(userID int64) (*model.Meeting, error) {
	// 验证用户是否存在
	user, err := s.userRepo.GetByID(userID)
	if err != nil {
		return nil, fmt.Errorf("failed to get user: %w", err)
	}
	if user == nil {
		return nil, ErrUserNotFound
	}

	participant, err := s.meetingRepo.GetActiveParticipantByUserID(userID)
	if err != nil {
		return nil, err
	}
	if participant == nil {
		return nil, nil // User is not in any active meeting
	}

	meeting, err := s.GetMeetingByID(participant.MeetingID)
	if err != nil {
		return nil, err
	}

	return meeting, nil
}

// LeaveMeeting removes a user from a meeting
func (s *meetingService) LeaveMeeting(participantID int64) error {
	if participantID <= 0 {
		return fmt.Errorf("invalid participant id")
	}

	participant, err := s.meetingRepo.GetParticipantByID(participantID)
	if err != nil {
		return err
	}
	if participant == nil {
		return fmt.Errorf("participant not found")
	}

	return s.meetingRepo.RemoveParticipant(participantID)
}

// LeaveMeetingByUserID removes a user from a meeting by user ID (默认主动离开)
func (s *meetingService) LeaveMeetingByUserID(meetingID int64, userID int64) error {
	return s.LeaveMeetingByUserIDWithReason(meetingID, userID, false)
}

// LeaveMeetingByUserIDWithReason removes a user from a meeting by user ID with reason
func (s *meetingService) LeaveMeetingByUserIDWithReason(meetingID int64, userID int64, removedByHost bool) error {
	participants, err := s.GetMeetingParticipants(meetingID)
	if err != nil {
		return err
	}

	// Find the participant by user ID
	for _, p := range participants {
		if p.UserID == userID && p.IsActive {
			return s.meetingRepo.RemoveParticipantWithReason(p.ID, removedByHost)
		}
	}

	return fmt.Errorf("participant not found")
}

// GetMeetingParticipants retrieves all participants of a meeting
func (s *meetingService) GetMeetingParticipants(meetingID int64) ([]*model.MeetingParticipant, error) {
	_, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	participants, err := s.meetingRepo.GetParticipants(meetingID)
	if err != nil {
		return nil, err
	}

	return participants, nil
}

// GetMeetingParticipantsWithUsers retrieves all participants with user information
func (s *meetingService) GetMeetingParticipantsWithUsers(meetingID int64) ([]*ParticipantInfo, error) {
	return s.GetMeetingParticipantsWithUsersAndMuteStatus(meetingID, nil, nil)
}

// GetMeetingParticipantsWithUsersAndMuteStatus retrieves all participants with user information and mute status
// This method uses an optimized JOIN query to avoid N+1 query problem
// meetingUUID: 如果提供，则使用提供的 UUID，否则会查询数据库获取（避免重复查询）
func (s *meetingService) GetMeetingParticipantsWithUsersAndMuteStatus(meetingID int64, getMuteStatus func(meetingUUID string, userID int64) bool, getMutedByHostStatus func(meetingUUID string, userID int64) bool, meetingUUID ...string) ([]*ParticipantInfo, error) {
	// Use optimized JOIN query to get participants with user info in a single query
	participantsWithUsers, err := s.meetingRepo.GetParticipantsWithUsers(meetingID)
	if err != nil {
		return nil, err
	}

	// 如果提供了 meetingUUID，直接使用；否则查询数据库获取
	var meetingUUIDStr string
	if len(meetingUUID) > 0 && meetingUUID[0] != "" {
		meetingUUIDStr = meetingUUID[0]
	} else {
		// Get meeting to get meeting UUID (needed for mute status functions)
		meeting, err := s.GetMeetingByID(meetingID)
		if err != nil {
			return nil, err
		}
		meetingUUIDStr = meeting.MeetingID
	}
	result := make([]*ParticipantInfo, 0, len(participantsWithUsers))
	
	for _, p := range participantsWithUsers {
		info := &ParticipantInfo{
			UserID:        p.UserID,
			Username:      p.Username,
			Nickname:      p.Nickname,
			Role:          p.Role,
			JoinTime:      p.JoinTime,
			IsMuted:       false,
			IsMutedByHost: false,
		}
		
		// Get mute status if function provided
		if getMuteStatus != nil {
			info.IsMuted = getMuteStatus(meetingUUIDStr, p.UserID)
		}
		// Get muted by host status if function provided
		if getMutedByHostStatus != nil {
			info.IsMutedByHost = getMutedByHostStatus(meetingUUIDStr, p.UserID)
		}
		
		result = append(result, info)
	}

	return result, nil
}

// GetParticipantByID retrieves a participant by ID
func (s *meetingService) GetParticipantByID(id int64) (*model.MeetingParticipant, error) {
	if id <= 0 {
		return nil, fmt.Errorf("invalid participant id")
	}

	participant, err := s.meetingRepo.GetParticipantByID(id)
	if err != nil {
		return nil, err
	}
	if participant == nil {
		return nil, fmt.Errorf("participant not found")
	}

	return participant, nil
}

// TransferHost 转交主持人身份
// 将会议的主持人从当前主持人转交给新主持人
func (s *meetingService) TransferHost(meetingID int64, currentHostUserID int64, newHostUserID int64) error {
	// 获取会议信息
	meeting, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return err
	}
	if meeting == nil {
		return ErrMeetingNotFound
	}

	// 验证当前用户是主持人
	if meeting.HostUserID != currentHostUserID {
		return fmt.Errorf("only the current host can transfer host role")
	}

	// 验证新主持人不能是自己
	if newHostUserID == currentHostUserID {
		return fmt.Errorf("cannot transfer host role to yourself")
	}

	// 验证新主持人用户存在
	_, err = s.userRepo.GetByID(newHostUserID)
	if err != nil {
		return fmt.Errorf("new host user not found: %w", err)
	}

	// 验证新主持人是会议的参与者
	participants, err := s.GetMeetingParticipants(meetingID)
	if err != nil {
		return fmt.Errorf("failed to get participants: %w", err)
	}

	newHostIsParticipant := false
	for _, p := range participants {
		if p.UserID == newHostUserID && p.IsActive {
			newHostIsParticipant = true
			break
		}
	}

	if !newHostIsParticipant {
		return fmt.Errorf("new host must be an active participant in the meeting")
	}

	// 更新会议的主持人ID
	if err := s.meetingRepo.UpdateHostUserID(meetingID, newHostUserID); err != nil {
		return fmt.Errorf("failed to update host user id: %w", err)
	}

	// 更新参与者的角色
	// 将原主持人的角色改为participant
	oldHostParticipant, err := s.meetingRepo.GetActiveParticipantByUserID(currentHostUserID)
	if err == nil && oldHostParticipant != nil && oldHostParticipant.MeetingID == meetingID {
		oldHostParticipant.Role = "participant"
		if err := s.meetingRepo.UpdateParticipant(oldHostParticipant); err != nil {
			// 记录错误但不阻止转交
			fmt.Printf("Warning: failed to update old host role: %v\n", err)
		}
	}

	// 将新主持人的角色改为host
	newHostParticipant, err := s.meetingRepo.GetActiveParticipantByUserID(newHostUserID)
	if err == nil && newHostParticipant != nil && newHostParticipant.MeetingID == meetingID {
		newHostParticipant.Role = "host"
		if err := s.meetingRepo.UpdateParticipant(newHostParticipant); err != nil {
			// 记录错误但不阻止转交
			fmt.Printf("Warning: failed to update new host role: %v\n", err)
		}
	}

	return nil
}

// generateInviteCode 已移至 invitation_service.go
