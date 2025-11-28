package model

import (
	"database/sql"
	"time"
)

// User represents a user in the system
type User struct {
	ID           int64        `json:"id" db:"id"`
	Username     string       `json:"username" db:"username"`
	Email        string       `json:"email" db:"email"`
	PasswordHash string       `json:"-" db:"password_hash"`
	Nickname     string       `json:"nickname" db:"nickname"`
	AvatarURL    string       `json:"avatar_url" db:"avatar_url"`
	CreatedAt    time.Time    `json:"created_at" db:"created_at"`
	UpdatedAt    time.Time    `json:"updated_at" db:"updated_at"`
	LastLoginAt  sql.NullTime `json:"last_login_at" db:"last_login_at"`
	IsActive     bool         `json:"is_active" db:"is_active"`
}
