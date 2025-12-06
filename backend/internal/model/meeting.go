package model

import (
	"time"

	"github.com/google/uuid"
	"gorm.io/gorm"
)

// Meeting represents a meeting in the system
type Meeting struct {
	ID              int64      `gorm:"primaryKey;autoIncrement" json:"id"`
	MeetingID       string     `gorm:"type:char(36);uniqueIndex;not null" json:"meeting_id"` // UUID存储为字符串
	Title           string     `gorm:"type:varchar(200)" json:"title"`
	Description     string     `gorm:"type:text" json:"description"`
	HostUserID      int64      `gorm:"index" json:"host_user_id"`
	MaxParticipants int        `gorm:"default:100" json:"max_participants"`
	StartTime       time.Time  `json:"start_time"`
	EndTime         *time.Time `json:"end_time"`
	IsActive        bool       `gorm:"default:true" json:"is_active"`
	CreatedAt       time.Time  `gorm:"autoCreateTime" json:"created_at"`
	UpdatedAt       time.Time  `gorm:"autoUpdateTime" json:"updated_at"`
}

// TableName 指定表名
func (Meeting) TableName() string {
	return "meetings"
}

// GetMeetingIDUUID 返回UUID类型的MeetingID
func (m *Meeting) GetMeetingIDUUID() uuid.UUID {
	if m.MeetingID == "" {
		return uuid.Nil
	}
	id, _ := uuid.Parse(m.MeetingID)
	return id
}

// SetMeetingIDUUID 设置UUID类型的MeetingID
func (m *Meeting) SetMeetingIDUUID(id uuid.UUID) {
	m.MeetingID = id.String()
}

// BeforeCreate GORM钩子函数：在创建前处理零值日期
func (m *Meeting) BeforeCreate(tx *gorm.DB) error {
	// 如果StartTime是零值，设置为当前时间
	if m.StartTime.IsZero() {
		m.StartTime = time.Now()
	}
	return nil
}

// Invitation represents an invitation to a meeting
type Invitation struct {
	ID         int64     `gorm:"primaryKey;autoIncrement" json:"id"`
	MeetingID  int64     `gorm:"index;not null" json:"meeting_id"`
	InviteCode string    `gorm:"type:varchar(50);uniqueIndex;not null" json:"invite_code"`
	ExpiresAt  time.Time `json:"expires_at"`
	MaxUses    int       `gorm:"default:1" json:"max_uses"`
	UsedCount  int       `gorm:"default:0" json:"used_count"`
	IsActive   bool      `gorm:"default:true" json:"is_active"`
	CreatedAt  time.Time `gorm:"autoCreateTime" json:"created_at"`
	CreatedBy  int64     `json:"created_by"`
}

// TableName 指定表名
func (Invitation) TableName() string {
	return "invitations"
}

// MeetingParticipant represents a participant in a meeting
type MeetingParticipant struct {
	ID            int64      `gorm:"primaryKey;autoIncrement" json:"id"`
	MeetingID    int64      `gorm:"index;not null" json:"meeting_id"`
	UserID        int64      `gorm:"index;not null" json:"user_id"`
	JoinTime      time.Time  `gorm:"autoCreateTime" json:"join_time"`
	LeaveTime     *time.Time `json:"leave_time"`
	Role          string     `gorm:"type:varchar(20);default:'participant'" json:"role"`
	IsActive      bool       `gorm:"default:true" json:"is_active"`
	RemovedByHost bool       `gorm:"default:false" json:"removed_by_host"` // 是否被主持人移除
}

// TableName 指定表名
func (MeetingParticipant) TableName() string {
	return "meeting_participants"
}

// 唯一约束：一个用户在一个会议中只能有一条记录
func (MeetingParticipant) UniqueIndex() []string {
	return []string{"meeting_id", "user_id"}
}
