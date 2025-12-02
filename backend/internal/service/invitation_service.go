package service

import (
	"fmt"
	"math/rand"
	"time"

	"meeting-app/internal/model"
	"meeting-app/internal/repository"
)

// generateInviteCode generates a random 4-digit invite code
func generateInviteCode() string {
	seededRand := rand.New(rand.NewSource(time.Now().UnixNano()))
	// 生成4位数字（1000-9999）
	code := seededRand.Intn(9000) + 1000
	return fmt.Sprintf("%04d", code)
}

// InvitationService defines the interface for invitation business logic
type InvitationService interface {
	CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error)
	GetInvitationByCode(code string) (*model.Invitation, error)
	ValidateInvitation(code string) (*model.Invitation, error)
	RevokeInvitation(code string) error
	IncrementInviteUsage(code string) error
}

// invitationService implements InvitationService interface
type invitationService struct {
	meetingRepo repository.MeetingRepository
}

// NewInvitationService creates a new instance of InvitationService
func NewInvitationService(meetingRepo repository.MeetingRepository) InvitationService {
	return &invitationService{
		meetingRepo: meetingRepo,
	}
}

// CreateInvitation creates a new invitation for a meeting
func (s *invitationService) CreateInvitation(meetingID int64, maxUses int, expirationHours int, createdBy int64) (*model.Invitation, error) {
	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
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
func (s *invitationService) GetInvitationByCode(code string) (*model.Invitation, error) {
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
func (s *invitationService) ValidateInvitation(code string) (*model.Invitation, error) {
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
func (s *invitationService) RevokeInvitation(code string) error {
	invitation, err := s.GetInvitationByCode(code)
	if err != nil {
		return err
	}

	invitation.IsActive = false
	return s.meetingRepo.UpdateInvitation(invitation)
}

// IncrementInviteUsage increments the usage count of an invitation
func (s *invitationService) IncrementInviteUsage(code string) error {
	return s.meetingRepo.IncrementInviteUsage(code)
}

