package service

import "errors"

var (
	ErrUserNotFound      = errors.New("user not found")
	ErrInvalidEmail      = errors.New("invalid email format")
	ErrInvalidUsername   = errors.New("invalid username format")
	ErrWeakPassword      = errors.New("password is too weak")
	ErrUserAlreadyExists = errors.New("user already exists")
	ErrInvalidPassword   = errors.New("invalid password")
	ErrMeetingNotFound   = errors.New("meeting not found")
	ErrInvalidInviteCode = errors.New("invalid invitation code")
	ErrInviteCodeExpired = errors.New("invitation code has expired")
	ErrMeetingNotActive  = errors.New("meeting is not active")
)
