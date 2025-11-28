package model

import (
	"database/sql"

	"time"

	"github.com/google/uuid"
)

// Meeting represents a meeting in the system
type Meeting struct {
	ID              int64        `json:"id" db:"id"`
	MeetingID       uuid.UUID    `json:"meeting_id" db:"meeting_id"`
	Title           string       `json:"title" db:"title"`
	Description     string       `json:"description" db:"description"`
	HostUserID      int64        `json:"host_user_id" db:"host_user_id"`
	MaxParticipants int          `json:"max_participants" db:"max_participants"`
	StartTime       time.Time    `json:"start_time" db:"start_time"`
	EndTime         sql.NullTime `json:"end_time" db:"end_time"`
	IsActive        bool         `json:"is_active" db:"is_active"`
	CreatedAt       time.Time    `json:"created_at" db:"created_at"`
	UpdatedAt       time.Time    `json:"updated_at" db:"updated_at"`
}

// Invitation represents an invitation to a meeting
type Invitation struct {
	ID         int64     `json:"id" db:"id"`
	MeetingID  int64     `json:"meeting_id" db:"meeting_id"`
	InviteCode string    `json:"invite_code" db:"invite_code"`
	ExpiresAt  time.Time `json:"expires_at" db:"expires_at"`
	MaxUses    int       `json:"max_uses" db:"max_uses"`
	UsedCount  int       `json:"used_count" db:"used_count"`
	IsActive   bool      `json:"is_active" db:"is_active"`
	CreatedAt  time.Time `json:"created_at" db:"created_at"`
	CreatedBy  int64     `json:"created_by" db:"created_by"`
}

// MeetingParticipant represents a participant in a meeting
type MeetingParticipant struct {
	ID        int64        `json:"id" db:"id"`
	MeetingID int64        `json:"meeting_id" db:"meeting_id"`
	UserID    int64        `json:"user_id" db:"user_id"`
	JoinTime  time.Time    `json:"join_time" db:"join_time"`
	LeaveTime sql.NullTime `json:"leave_time" db:"leave_time"`
	Role      string       `json:"role" db:"role"`
	IsActive  bool         `json:"is_active" db:"is_active"`
}
