package service

import (
	"fmt"
	"math/rand"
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

	CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error)
	GetInvitationByCode(code string) (*model.Invitation, error)
	ValidateInvitation(code string) (*model.Invitation, error)
	RevokeInvitation(code string) error
	IncrementInviteUsage(code string) error

	JoinMeeting(meetingID int64, userID int64, role string) (*model.MeetingParticipant, error)
	GetUserActiveMeeting(userID int64) (*model.Meeting, error)
	LeaveMeeting(participantID int64) error
	LeaveMeetingByUserID(meetingID int64, userID int64) error
	GetMeetingParticipants(meetingID int64) ([]*model.MeetingParticipant, error)
	GetMeetingParticipantsWithUsers(meetingID int64) ([]*ParticipantInfo, error)
	GetMeetingParticipantsWithUsersAndMuteStatus(meetingID int64, getMuteStatus func(meetingUUID string, userID int64) bool, getMutedByHostStatus func(meetingUUID string, userID int64) bool) ([]*ParticipantInfo, error)
	GetParticipantByID(id int64) (*model.MeetingParticipant, error)
	TransferHost(meetingID int64, currentHostUserID int64, newHostUserID int64) error
}

// meetingService implements MeetingService interface
type meetingService struct {
	meetingRepo repository.MeetingRepository
	userRepo    repository.UserRepository
}

// NewMeetingService creates a new instance of MeetingService
func NewMeetingService(meetingRepo repository.MeetingRepository, userRepo repository.UserRepository) MeetingService {
	return &meetingService{
		meetingRepo: meetingRepo,
		userRepo:    userRepo,
	}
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
func (s *meetingService) CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error) {
	meeting, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	if !meeting.IsActive {
		return nil, ErrMeetingNotActive
	}

	// 生成4位数字邀请码，如果已存在则重试（最多重试10次）
	var inviteCode string
	maxRetries := 10
	for i := 0; i < maxRetries; i++ {
		inviteCode = generateInviteCode()
		// 检查邀请码是否已存在
		existing, err := s.meetingRepo.GetInvitationByCode(inviteCode)
		if err != nil {
			return nil, fmt.Errorf("failed to check invitation code: %w", err)
		}
		if existing == nil {
			// 邀请码不存在，可以使用
			break
		}
		// 如果已存在且是最后一次重试，返回错误
		if i == maxRetries-1 {
			return nil, fmt.Errorf("failed to generate unique invitation code after %d attempts", maxRetries)
		}
	}

	expiresAt := time.Now().Add(time.Duration(expirationHours) * time.Hour)

	invitation := &model.Invitation{
		MeetingID:  meeting.ID,
		InviteCode: inviteCode,
		ExpiresAt:  expiresAt,
		MaxUses:    maxUses,
		UsedCount:  0,
		IsActive:   true,
		CreatedBy:  createdBy,
	}

	if err := s.meetingRepo.CreateInvitation(invitation); err != nil {
		return nil, fmt.Errorf("failed to create invitation: %w", err)
	}

	return invitation, nil
}

// GetInvitationByCode retrieves an invitation by code
func (s *meetingService) GetInvitationByCode(code string) (*model.Invitation, error) {
	if code == "" {
		return nil, fmt.Errorf("invitation code cannot be empty")
	}

	invitation, err := s.meetingRepo.GetInvitationByCode(code)
	if err != nil {
		return nil, err
	}
	if invitation == nil {
		return nil, ErrInvalidInviteCode
	}

	return invitation, nil
}

// ValidateInvitation validates if an invitation is still usable
func (s *meetingService) ValidateInvitation(code string) (*model.Invitation, error) {
	invitation, err := s.GetInvitationByCode(code)
	if err != nil {
		return nil, err
	}

	if !invitation.IsActive {
		return nil, fmt.Errorf("invitation is not active")
	}

	if time.Now().After(invitation.ExpiresAt) {
		return nil, ErrInviteCodeExpired
	}

	if invitation.MaxUses > 0 && invitation.UsedCount >= invitation.MaxUses {
		return nil, fmt.Errorf("invitation has reached maximum uses")
	}

	return invitation, nil
}

// RevokeInvitation revokes an invitation
func (s *meetingService) RevokeInvitation(code string) error {
	invitation, err := s.GetInvitationByCode(code)
	if err != nil {
		return err
	}

	invitation.IsActive = false
	return s.meetingRepo.UpdateInvitation(invitation)
}

// IncrementInviteUsage increments the usage count of an invitation
func (s *meetingService) IncrementInviteUsage(code string) error {
	return s.meetingRepo.IncrementInviteUsage(code)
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

	// Check if user is already in another active meeting
	existingParticipant, err := s.meetingRepo.GetActiveParticipantByUserID(userID)
	if err != nil {
		return nil, fmt.Errorf("failed to check existing participation: %w", err)
	}

	// If user is already in this meeting, return the existing participant
	if existingParticipant != nil && existingParticipant.MeetingID == meeting.ID {
		return existingParticipant, nil
	}

	// If user is already in a different meeting, return error to let frontend handle confirmation
	if existingParticipant != nil {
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

// LeaveMeetingByUserID removes a user from a meeting by user ID
func (s *meetingService) LeaveMeetingByUserID(meetingID int64, userID int64) error {
	participants, err := s.GetMeetingParticipants(meetingID)
	if err != nil {
		return err
	}

	// Find the participant by user ID
	for _, p := range participants {
		if p.UserID == userID && p.IsActive {
			return s.meetingRepo.RemoveParticipant(p.ID)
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
func (s *meetingService) GetMeetingParticipantsWithUsersAndMuteStatus(meetingID int64, getMuteStatus func(meetingUUID string, userID int64) bool, getMutedByHostStatus func(meetingUUID string, userID int64) bool) ([]*ParticipantInfo, error) {
	// Use optimized JOIN query to get participants with user info in a single query
	participantsWithUsers, err := s.meetingRepo.GetParticipantsWithUsers(meetingID)
	if err != nil {
		return nil, err
	}

	// Get meeting to get meeting UUID (needed for mute status functions)
	meeting, err := s.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	meetingUUID := meeting.MeetingID // MeetingID已经是string类型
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
			info.IsMuted = getMuteStatus(meetingUUID, p.UserID)
		}
		// Get muted by host status if function provided
		if getMutedByHostStatus != nil {
			info.IsMutedByHost = getMutedByHostStatus(meetingUUID, p.UserID)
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

// generateInviteCode generates a random 4-digit invite code
func generateInviteCode() string {
	seededRand := rand.New(rand.NewSource(time.Now().UnixNano()))
	// 生成4位数字（1000-9999）
	code := seededRand.Intn(9000) + 1000
	return fmt.Sprintf("%04d", code)
}
