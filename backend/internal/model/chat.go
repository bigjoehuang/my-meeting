package model

import (
	"time"
)

// ChatMessage represents a chat message in a meeting
type ChatMessage struct {
	ID           int64     `json:"id" db:"id"`
	MeetingID    int64     `json:"meeting_id" db:"meeting_id"`
	SenderUserID int64     `json:"sender_user_id" db:"sender_user_id"`
	MessageType  string    `json:"message_type" db:"message_type"`
	Content      string    `json:"content" db:"content"`
	SentAt       time.Time `json:"sent_at" db:"sent_at"`
	IsDeleted    bool      `json:"is_deleted" db:"is_deleted"`
}

// Recording represents a meeting recording
type Recording struct {
	ID          int64     `json:"id" db:"id"`
	MeetingID   int64     `json:"meeting_id" db:"meeting_id"`
	FileURL     string    `json:"file_url" db:"file_url"`
	FileSize    int64     `json:"file_size" db:"file_size"`
	Duration    int       `json:"duration" db:"duration"`
	CreatedAt   time.Time `json:"created_at" db:"created_at"`
	CreatedBy   int64     `json:"created_by" db:"created_by"`
	IsAvailable bool      `json:"is_available" db:"is_available"`
}
