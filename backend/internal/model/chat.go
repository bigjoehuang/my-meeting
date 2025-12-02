package model

import (
	"time"
)

// ChatMessage represents a chat message in a meeting
type ChatMessage struct {
	ID           int64     `gorm:"primaryKey;autoIncrement" json:"id"`
	MeetingID    int64     `gorm:"index;not null" json:"meeting_id"`
	SenderUserID int64     `gorm:"index" json:"sender_user_id"`
	MessageType  string    `gorm:"type:varchar(20);default:'text'" json:"message_type"`
	Content      string    `gorm:"type:text" json:"content"`
	SentAt       time.Time `gorm:"autoCreateTime;index" json:"sent_at"`
	IsDeleted    bool      `gorm:"default:false" json:"is_deleted"`
}

// TableName 指定表名
func (ChatMessage) TableName() string {
	return "chat_messages"
}

// Recording represents a meeting recording
type Recording struct {
	ID          int64     `gorm:"primaryKey;autoIncrement" json:"id"`
	MeetingID   int64     `gorm:"index;not null" json:"meeting_id"`
	FileURL     string    `gorm:"type:text;not null" json:"file_url"`
	FileSize    int64     `json:"file_size"`
	Duration    int       `json:"duration"` // 秒
	CreatedAt   time.Time `gorm:"autoCreateTime" json:"created_at"`
	CreatedBy   int64     `gorm:"index" json:"created_by"`
	IsAvailable bool      `gorm:"default:true" json:"is_available"`
}

// TableName 指定表名
func (Recording) TableName() string {
	return "recordings"
}
