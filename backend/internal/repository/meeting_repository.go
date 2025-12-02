package repository

import (
	"database/sql"
	"time"

	"github.com/google/uuid"
	"meeting-app/internal/model"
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
	GetActiveParticipantByUserID(userID int64) (*model.MeetingParticipant, error)
	RemoveParticipant(id int64) error
	UpdateParticipant(participant *model.MeetingParticipant) error
	UpdateHostUserID(meetingID int64, newHostUserID int64) error
}

// ParticipantWithUser contains participant information with user details
// This is used for optimized JOIN queries to avoid N+1 problem
type ParticipantWithUser struct {
	// Participant fields
	ParticipantID int64        `db:"participant_id"`
	MeetingID     int64        `db:"meeting_id"`
	UserID        int64        `db:"user_id"`
	JoinTime      time.Time    `db:"join_time"`
	LeaveTime     sql.NullTime `db:"leave_time"`
	Role          string       `db:"role"`
	IsActive      bool         `db:"is_active"`
	// User fields
	Username  string `db:"username"`
	Email     string `db:"email"`
	Nickname  string `db:"nickname"`
	AvatarURL string `db:"avatar_url"`
}

// meetingRepository implements MeetingRepository interface
type meetingRepository struct {
	db      *sql.DB
	adapter *SQLAdapter
}

// NewMeetingRepository creates a new instance of MeetingRepository
func NewMeetingRepository(db *sql.DB) MeetingRepository {
	return &meetingRepository{
		db:      db,
		adapter: NewSQLAdapter(),
	}
}

// CreateMeeting inserts a new meeting into the database
func (r *meetingRepository) CreateMeeting(meeting *model.Meeting) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		// MySQL使用LAST_INSERT_ID()
		query := `
			INSERT INTO meetings (meeting_id, title, description, host_user_id, max_participants, start_time, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, meeting.MeetingID.String(), meeting.Title, meeting.Description, meeting.HostUserID,
			meeting.MaxParticipants, meeting.StartTime, now, now)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		meeting.ID = id
		meeting.CreatedAt = now
		meeting.UpdatedAt = now
		return nil
	} else {
		// PostgreSQL使用RETURNING
		query := `
			INSERT INTO meetings (meeting_id, title, description, host_user_id, max_participants, start_time, created_at, updated_at)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
			RETURNING id, created_at, updated_at`
		
		err := r.db.QueryRow(query, meeting.MeetingID, meeting.Title, meeting.Description, meeting.HostUserID,
			meeting.MaxParticipants, meeting.StartTime, now, now).
			Scan(&meeting.ID, &meeting.CreatedAt, &meeting.UpdatedAt)
		
		if err != nil {
			return err
		}
		
		meeting.CreatedAt = now
		meeting.UpdatedAt = now
		return nil
	}
}

// GetMeetingByID retrieves a meeting by ID
func (r *meetingRepository) GetMeetingByID(id int64) (*model.Meeting, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, title, description, host_user_id, max_participants, start_time, end_time, is_active, created_at, updated_at
		FROM meetings
		WHERE id = $1`)

	meeting := &model.Meeting{}
	var meetingIDStr string
	err := r.db.QueryRow(query, id).
		Scan(&meeting.ID, &meetingIDStr, &meeting.Title, &meeting.Description, &meeting.HostUserID,
			&meeting.MaxParticipants, &meeting.StartTime, &meeting.EndTime, &meeting.IsActive,
			&meeting.CreatedAt, &meeting.UpdatedAt)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	// 解析UUID（MySQL存储为字符串，PostgreSQL也先读取为字符串再解析）
	meeting.MeetingID, err = uuid.Parse(meetingIDStr)
	if err != nil {
		return nil, err
	}

	return meeting, nil
}

// GetMeetingByMeetingID retrieves a meeting by meeting ID
func (r *meetingRepository) GetMeetingByMeetingID(meetingID string) (*model.Meeting, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, title, description, host_user_id, max_participants, start_time, end_time, is_active, created_at, updated_at
		FROM meetings
		WHERE meeting_id = $1`)

	meeting := &model.Meeting{}
	var meetingIDStr string
	err := r.db.QueryRow(query, meetingID).
		Scan(&meeting.ID, &meetingIDStr, &meeting.Title, &meeting.Description, &meeting.HostUserID,
			&meeting.MaxParticipants, &meeting.StartTime, &meeting.EndTime, &meeting.IsActive,
			&meeting.CreatedAt, &meeting.UpdatedAt)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	// 解析UUID（MySQL存储为字符串，PostgreSQL也先读取为字符串再解析）
	meeting.MeetingID, err = uuid.Parse(meetingIDStr)
	if err != nil {
		return nil, err
	}

	return meeting, nil
}

// UpdateMeeting updates a meeting's information
func (r *meetingRepository) UpdateMeeting(meeting *model.Meeting) error {
	query := r.adapter.ConvertPlaceholders(`
		UPDATE meetings
		SET title = $1, description = $2, max_participants = $3, updated_at = $4
		WHERE id = $5`)

	now := time.Now()
	result, err := r.db.Exec(query, meeting.Title, meeting.Description, meeting.MaxParticipants, now, meeting.ID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	meeting.UpdatedAt = now
	return nil
}

// DeleteMeeting removes a meeting from the database
func (r *meetingRepository) DeleteMeeting(id int64) error {
	query := r.adapter.ConvertPlaceholders(`DELETE FROM meetings WHERE id = $1`)

	result, err := r.db.Exec(query, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// EndMeeting marks a meeting as ended
func (r *meetingRepository) EndMeeting(id int64) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE meetings SET end_time = $1, is_active = false, updated_at = $2 WHERE id = $3`)

	now := time.Now()
	result, err := r.db.Exec(query, now, now, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// CreateInvitation inserts a new invitation into the database
func (r *meetingRepository) CreateInvitation(invitation *model.Invitation) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		query := `
			INSERT INTO invitations (meeting_id, invite_code, expires_at, max_uses, created_at, created_by)
			VALUES (?, ?, ?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, invitation.MeetingID, invitation.InviteCode, invitation.ExpiresAt,
			invitation.MaxUses, now, invitation.CreatedBy)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		invitation.ID = id
		invitation.CreatedAt = now
		return nil
	} else {
		query := `
			INSERT INTO invitations (meeting_id, invite_code, expires_at, max_uses, created_at, created_by)
			VALUES ($1, $2, $3, $4, $5, $6)
			RETURNING id, created_at`
		
		err := r.db.QueryRow(query, invitation.MeetingID, invitation.InviteCode, invitation.ExpiresAt,
			invitation.MaxUses, now, invitation.CreatedBy).
			Scan(&invitation.ID, &invitation.CreatedAt)
		
		if err != nil {
			return err
		}
		
		invitation.CreatedAt = now
		return nil
	}
}

// GetInvitationByCode retrieves an invitation by code
func (r *meetingRepository) GetInvitationByCode(code string) (*model.Invitation, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, invite_code, expires_at, max_uses, used_count, is_active, created_at, created_by
		FROM invitations
		WHERE invite_code = $1`)

	invitation := &model.Invitation{}
	err := r.db.QueryRow(query, code).
		Scan(&invitation.ID, &invitation.MeetingID, &invitation.InviteCode, &invitation.ExpiresAt,
			&invitation.MaxUses, &invitation.UsedCount, &invitation.IsActive, &invitation.CreatedAt, &invitation.CreatedBy)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return invitation, nil
}

// UpdateInvitation updates an invitation's information
func (r *meetingRepository) UpdateInvitation(invitation *model.Invitation) error {
	query := r.adapter.ConvertPlaceholders(`
		UPDATE invitations
		SET expires_at = $1, max_uses = $2, is_active = $3, updated_at = $4
		WHERE id = $5`)

	now := time.Now()
	result, err := r.db.Exec(query, invitation.ExpiresAt, invitation.MaxUses, invitation.IsActive, now, invitation.ID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	invitation.CreatedAt = now
	return nil
}

// DeleteInvitation removes an invitation from the database
func (r *meetingRepository) DeleteInvitation(id int64) error {
	query := r.adapter.ConvertPlaceholders(`DELETE FROM invitations WHERE id = $1`)

	result, err := r.db.Exec(query, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// IncrementInviteUsage increments the usage count of an invitation
func (r *meetingRepository) IncrementInviteUsage(code string) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE invitations SET used_count = used_count + 1 WHERE invite_code = $1`)

	result, err := r.db.Exec(query, code)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// AddParticipant adds a participant to a meeting
func (r *meetingRepository) AddParticipant(participant *model.MeetingParticipant) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		query := `
			INSERT INTO meeting_participants (meeting_id, user_id, role, join_time)
			VALUES (?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, participant.MeetingID, participant.UserID, participant.Role, now)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		participant.ID = id
		participant.JoinTime = now
		return nil
	} else {
		query := `
			INSERT INTO meeting_participants (meeting_id, user_id, role, join_time)
			VALUES ($1, $2, $3, $4)
			RETURNING id, join_time`
		
		err := r.db.QueryRow(query, participant.MeetingID, participant.UserID, participant.Role, now).
			Scan(&participant.ID, &participant.JoinTime)
		
		if err != nil {
			return err
		}
		
		participant.JoinTime = now
		return nil
	}
}

// GetParticipants retrieves all participants for a meeting
func (r *meetingRepository) GetParticipants(meetingID int64) ([]*model.MeetingParticipant, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, user_id, join_time, leave_time, role, is_active
		FROM meeting_participants
		WHERE meeting_id = $1 AND is_active = true
		ORDER BY join_time`)

	rows, err := r.db.Query(query, meetingID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var participants []*model.MeetingParticipant
	for rows.Next() {
		participant := &model.MeetingParticipant{}
		err := rows.Scan(&participant.ID, &participant.MeetingID, &participant.UserID,
			&participant.JoinTime, &participant.LeaveTime, &participant.Role, &participant.IsActive)
		if err != nil {
			return nil, err
		}
		participants = append(participants, participant)
	}

	if err = rows.Err(); err != nil {
		return nil, err
	}

	return participants, nil
}

// GetParticipantsWithUsers retrieves all participants with their user information using a JOIN query
// This method eliminates the N+1 query problem by fetching all data in a single query
func (r *meetingRepository) GetParticipantsWithUsers(meetingID int64) ([]*ParticipantWithUser, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT 
			mp.id AS participant_id,
			mp.meeting_id,
			mp.user_id,
			mp.join_time,
			mp.leave_time,
			mp.role,
			mp.is_active,
			u.username,
			u.email,
			u.nickname,
			u.avatar_url
		FROM meeting_participants mp
		INNER JOIN users u ON mp.user_id = u.id
		WHERE mp.meeting_id = $1 AND mp.is_active = true
		ORDER BY mp.join_time`)

	rows, err := r.db.Query(query, meetingID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var participants []*ParticipantWithUser
	for rows.Next() {
		participant := &ParticipantWithUser{}
		err := rows.Scan(
			&participant.ParticipantID,
			&participant.MeetingID,
			&participant.UserID,
			&participant.JoinTime,
			&participant.LeaveTime,
			&participant.Role,
			&participant.IsActive,
			&participant.Username,
			&participant.Email,
			&participant.Nickname,
			&participant.AvatarURL,
		)
		if err != nil {
			return nil, err
		}
		participants = append(participants, participant)
	}

	if err = rows.Err(); err != nil {
		return nil, err
	}

	return participants, nil
}

// GetParticipantByID retrieves a participant by ID
func (r *meetingRepository) GetParticipantByID(id int64) (*model.MeetingParticipant, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, user_id, join_time, leave_time, role, is_active
		FROM meeting_participants
		WHERE id = $1`)

	participant := &model.MeetingParticipant{}
	err := r.db.QueryRow(query, id).
		Scan(&participant.ID, &participant.MeetingID, &participant.UserID,
			&participant.JoinTime, &participant.LeaveTime, &participant.Role, &participant.IsActive)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return participant, nil
}

// GetActiveParticipantByUserID retrieves the active participant record for a user
// Returns the participant if user is in an active meeting, nil if not in any meeting
func (r *meetingRepository) GetActiveParticipantByUserID(userID int64) (*model.MeetingParticipant, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT mp.id, mp.meeting_id, mp.user_id, mp.join_time, mp.leave_time, mp.role, mp.is_active
		FROM meeting_participants mp
		INNER JOIN meetings m ON mp.meeting_id = m.id
		WHERE mp.user_id = $1 AND mp.is_active = true AND m.is_active = true
		ORDER BY mp.join_time DESC
		LIMIT 1`)

	participant := &model.MeetingParticipant{}
	err := r.db.QueryRow(query, userID).Scan(
		&participant.ID, &participant.MeetingID, &participant.UserID,
		&participant.JoinTime, &participant.LeaveTime, &participant.Role, &participant.IsActive)

	if err == sql.ErrNoRows {
		return nil, nil // User is not in any active meeting
	}
	if err != nil {
		return nil, err
	}

	return participant, nil
}

// RemoveParticipant removes a participant from a meeting
func (r *meetingRepository) RemoveParticipant(id int64) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE meeting_participants SET is_active = false, leave_time = $1 WHERE id = $2`)

	now := time.Now()
	result, err := r.db.Exec(query, now, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// UpdateParticipant updates a participant's information
func (r *meetingRepository) UpdateParticipant(participant *model.MeetingParticipant) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE meeting_participants SET role = $1 WHERE id = $2`)

	result, err := r.db.Exec(query, participant.Role, participant.ID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// UpdateHostUserID 更新会议的主持人ID
func (r *meetingRepository) UpdateHostUserID(meetingID int64, newHostUserID int64) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE meetings SET host_user_id = $1, updated_at = $2 WHERE id = $3`)

	now := time.Now()
	result, err := r.db.Exec(query, newHostUserID, now, meetingID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}
