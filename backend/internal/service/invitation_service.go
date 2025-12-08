package service

import (
	"fmt"
	"time"

	"meeting-app/internal/model"
	"meeting-app/internal/repository"
)

// Note: generateInviteCode is no longer used
// Invite codes are now the meeting's MeetingID (UUID)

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
// The invite code is the meeting's MeetingID (UUID)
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

	// 使用会议ID（UUID）作为邀请码
	inviteCode := meeting.MeetingID

	// 检查是否已存在该邀请码的邀请
	existing, err := s.meetingRepo.GetInvitationByCode(inviteCode)
	if err != nil {
		return nil, fmt.Errorf("failed to check invitation code: %w", err)
	}

	expiresAt := time.Now().Add(time.Duration(expirationHours) * time.Hour)

	// 如果已存在邀请，更新其过期时间和使用限制
	if existing != nil {
		existing.ExpiresAt = expiresAt
		existing.MaxUses = maxUses
		existing.IsActive = true
		existing.CreatedBy = createdBy
		
		if err := s.meetingRepo.UpdateInvitation(existing); err != nil {
			return nil, fmt.Errorf("failed to update invitation: %w", err)
		}
		
		return existing, nil
	}

	// 创建新邀请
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

