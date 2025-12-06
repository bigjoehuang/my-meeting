package repository

import (
	"errors"
	"time"

	"meeting-app/internal/model"

	"github.com/google/uuid"
	"gorm.io/gorm"
)

// MeetingRepository defines the interface for meeting data operations
type MeetingRepository interface {
	CreateMeeting(meeting *model.Meeting) error
	GetMeetingByID(id int64) (*model.Meeting, error)
	GetMeetingByMeetingID(meetingID string) (*model.Meeting, error)
	UpdateMeeting(meeting *model.Meeting) error
	DeleteMeeting(id int64) error
	EndMeeting(id int64) error

	CreateInvitation(invitation *model.Invitation) error
	GetInvitationByCode(code string) (*model.Invitation, error)
	UpdateInvitation(invitation *model.Invitation) error
	DeleteInvitation(id int64) error
	IncrementInviteUsage(code string) error

	AddParticipant(participant *model.MeetingParticipant) error
	GetParticipants(meetingID int64) ([]*model.MeetingParticipant, error)
	GetParticipantsWithUsers(meetingID int64) ([]*ParticipantWithUser, error)
	GetParticipantByID(id int64) (*model.MeetingParticipant, error)
	GetParticipantByMeetingIDAndUserID(meetingID int64, userID int64) (*model.MeetingParticipant, error)
	GetActiveParticipantByUserID(userID int64) (*model.MeetingParticipant, error)
	GetActiveParticipantByUserIDExcludingMeeting(userID int64, excludeMeetingID int64) (*model.MeetingParticipant, error)
	RemoveParticipant(id int64) error
	RemoveParticipantWithReason(id int64, removedByHost bool) error
	UpdateParticipant(participant *model.MeetingParticipant) error
	UpdateHostUserID(meetingID int64, newHostUserID int64) error
}

// ParticipantWithUser contains participant information with user details
// This is used for optimized JOIN queries to avoid N+1 problem
type ParticipantWithUser struct {
	// Participant fields
	ParticipantID int64      `gorm:"column:participant_id"`
	MeetingID     int64      `gorm:"column:meeting_id"`
	UserID        int64      `gorm:"column:user_id"`
	JoinTime      time.Time  `gorm:"column:join_time"`
	LeaveTime     *time.Time `gorm:"column:leave_time"`
	Role          string     `gorm:"column:role"`
	IsActive      bool       `gorm:"column:is_active"`
	// User fields
	Username  string `gorm:"column:username"`
	Email     string `gorm:"column:email"`
	Nickname  string `gorm:"column:nickname"`
	AvatarURL string `gorm:"column:avatar_url"`
}

// meetingRepository implements MeetingRepository interface
type meetingRepository struct {
	db *gorm.DB
}

// NewMeetingRepository creates a new instance of MeetingRepository
func NewMeetingRepository(db *gorm.DB) MeetingRepository {
	return &meetingRepository{
		db: db,
	}
}

// CreateMeeting inserts a new meeting into the database
func (r *meetingRepository) CreateMeeting(meeting *model.Meeting) error {
	// 确保MeetingID是字符串格式
	if meeting.MeetingID == "" {
		meeting.SetMeetingIDUUID(uuid.New())
	}
	return r.db.Create(meeting).Error
}

// GetMeetingByID retrieves a meeting by ID
func (r *meetingRepository) GetMeetingByID(id int64) (*model.Meeting, error) {
	var meeting model.Meeting
	err := r.db.First(&meeting, id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &meeting, nil
}

// GetMeetingByMeetingID retrieves a meeting by meeting ID (UUID string)
func (r *meetingRepository) GetMeetingByMeetingID(meetingID string) (*model.Meeting, error) {
	var meeting model.Meeting
	err := r.db.Where("meeting_id = ?", meetingID).First(&meeting).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &meeting, nil
}

// UpdateMeeting updates a meeting's information
func (r *meetingRepository) UpdateMeeting(meeting *model.Meeting) error {
	result := r.db.Model(meeting).Updates(map[string]interface{}{
		"title":            meeting.Title,
		"description":      meeting.Description,
		"max_participants": meeting.MaxParticipants,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// DeleteMeeting removes a meeting from the database
func (r *meetingRepository) DeleteMeeting(id int64) error {
	result := r.db.Delete(&model.Meeting{}, id)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// EndMeeting marks a meeting as ended
func (r *meetingRepository) EndMeeting(id int64) error {
	now := time.Now()
	result := r.db.Model(&model.Meeting{}).Where("id = ?", id).Updates(map[string]interface{}{
		"end_time":   now,
		"is_active":  false,
		"updated_at": now,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// CreateInvitation inserts a new invitation into the database
func (r *meetingRepository) CreateInvitation(invitation *model.Invitation) error {
	return r.db.Create(invitation).Error
}

// GetInvitationByCode retrieves an invitation by code
func (r *meetingRepository) GetInvitationByCode(code string) (*model.Invitation, error) {
	var invitation model.Invitation
	err := r.db.Where("invite_code = ?", code).First(&invitation).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &invitation, nil
}

// UpdateInvitation updates an invitation's information
func (r *meetingRepository) UpdateInvitation(invitation *model.Invitation) error {
	result := r.db.Model(invitation).Updates(map[string]interface{}{
		"expires_at": invitation.ExpiresAt,
		"max_uses":   invitation.MaxUses,
		"is_active":  invitation.IsActive,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// DeleteInvitation removes an invitation from the database
func (r *meetingRepository) DeleteInvitation(id int64) error {
	result := r.db.Delete(&model.Invitation{}, id)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// IncrementInviteUsage increments the usage count of an invitation
func (r *meetingRepository) IncrementInviteUsage(code string) error {
	result := r.db.Model(&model.Invitation{}).
		Where("invite_code = ?", code).
		Update("used_count", gorm.Expr("used_count + 1"))
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// AddParticipant adds a participant to a meeting
func (r *meetingRepository) AddParticipant(participant *model.MeetingParticipant) error {
	return r.db.Create(participant).Error
}

// GetParticipants retrieves all participants for a meeting
func (r *meetingRepository) GetParticipants(meetingID int64) ([]*model.MeetingParticipant, error) {
	var participants []*model.MeetingParticipant
	err := r.db.Where("meeting_id = ? AND is_active = ?", meetingID, true).
		Order("join_time").
		Find(&participants).Error
	if err != nil {
		return nil, err
	}
	return participants, nil
}

// GetParticipantsWithUsers retrieves all participants with their user information using a JOIN query
// This method eliminates the N+1 query problem by fetching all data in a single query
func (r *meetingRepository) GetParticipantsWithUsers(meetingID int64) ([]*ParticipantWithUser, error) {
	var results []*ParticipantWithUser
	err := r.db.Table("meeting_participants").
		Select(`
			meeting_participants.id AS participant_id,
			meeting_participants.meeting_id,
			meeting_participants.user_id,
			meeting_participants.join_time,
			meeting_participants.leave_time,
			meeting_participants.role,
			meeting_participants.is_active,
			users.username,
			users.email,
			users.nickname,
			users.avatar_url
		`).
		Joins("INNER JOIN users ON meeting_participants.user_id = users.id").
		Where("meeting_participants.meeting_id = ? AND meeting_participants.is_active = ?", meetingID, true).
		Order("meeting_participants.join_time").
		Scan(&results).Error
	if err != nil {
		return nil, err
	}
	return results, nil
}

// GetParticipantByID retrieves a participant by ID
func (r *meetingRepository) GetParticipantByID(id int64) (*model.MeetingParticipant, error) {
	var participant model.MeetingParticipant
	err := r.db.First(&participant, id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &participant, nil
}

// GetParticipantByMeetingIDAndUserID retrieves a participant record by meeting ID and user ID
// This method returns the participant record regardless of is_active status
// Used to check if a user was previously in a meeting (including removed participants)
func (r *meetingRepository) GetParticipantByMeetingIDAndUserID(meetingID int64, userID int64) (*model.MeetingParticipant, error) {
	var participant model.MeetingParticipant
	err := r.db.Where("meeting_id = ? AND user_id = ?", meetingID, userID).
		Order("join_time DESC").
		Limit(1).
		First(&participant).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &participant, nil
}

// GetActiveParticipantByUserID retrieves the active participant record for a user
// Returns the participant if user is in an active meeting, nil if not in any meeting
func (r *meetingRepository) GetActiveParticipantByUserID(userID int64) (*model.MeetingParticipant, error) {
	var participant model.MeetingParticipant
	err := r.db.Table("meeting_participants").
		Select("meeting_participants.*").
		Joins("INNER JOIN meetings ON meeting_participants.meeting_id = meetings.id").
		Where("meeting_participants.user_id = ? AND meeting_participants.is_active = ? AND meetings.is_active = ?", userID, true, true).
		Order("meeting_participants.join_time DESC").
		Limit(1).
		First(&participant).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &participant, nil
}

// GetActiveParticipantByUserIDExcludingMeeting retrieves the active participant record for a user
// excluding the specified meeting ID. This is useful when checking if a user is in another meeting
// when trying to join a specific meeting.
// Returns the participant if user is in another active meeting, nil if not in any other meeting
func (r *meetingRepository) GetActiveParticipantByUserIDExcludingMeeting(userID int64, excludeMeetingID int64) (*model.MeetingParticipant, error) {
	var participant model.MeetingParticipant
	err := r.db.Table("meeting_participants").
		Select("meeting_participants.*").
		Joins("INNER JOIN meetings ON meeting_participants.meeting_id = meetings.id").
		Where("meeting_participants.user_id = ? AND meeting_participants.meeting_id != ? AND meeting_participants.is_active = ? AND meetings.is_active = ?", userID, excludeMeetingID, true, true).
		Order("meeting_participants.join_time DESC").
		Limit(1).
		First(&participant).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &participant, nil
}

// RemoveParticipant removes a participant from a meeting (默认主动离开)
func (r *meetingRepository) RemoveParticipant(id int64) error {
	return r.RemoveParticipantWithReason(id, false)
}

// RemoveParticipantWithReason removes a participant from a meeting with reason
func (r *meetingRepository) RemoveParticipantWithReason(id int64, removedByHost bool) error {
	now := time.Now()
	result := r.db.Model(&model.MeetingParticipant{}).Where("id = ?", id).Updates(map[string]interface{}{
		"is_active":       false,
		"leave_time":      now,
		"removed_by_host": removedByHost,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// UpdateParticipant updates a participant's information
func (r *meetingRepository) UpdateParticipant(participant *model.MeetingParticipant) error {
	result := r.db.Model(participant).Update("role", participant.Role)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// UpdateHostUserID 更新会议的主持人ID
func (r *meetingRepository) UpdateHostUserID(meetingID int64, newHostUserID int64) error {
	now := time.Now()
	result := r.db.Model(&model.Meeting{}).Where("id = ?", meetingID).Updates(map[string]interface{}{
		"host_user_id": newHostUserID,
		"updated_at":   now,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}
