package errors

import (
	"meeting-app/internal/service"
)

// MapServiceErrorToAppError maps service layer errors to AppError
// This function provides a direct mapping from service errors to application errors
func MapServiceErrorToAppError(err error) *AppError {
	if err == nil {
		return nil
	}

	// Check if it's already an AppError
	if appErr, ok := err.(*AppError); ok {
		return appErr
	}

	// Map service errors to error codes
	switch err {
	case service.ErrUserNotFound:
		return NewAppError(ErrCodeUserNotFound, "User not found")
	case service.ErrUserAlreadyExists:
		return NewAppError(ErrCodeUserAlreadyExists, "User already exists")
	case service.ErrInvalidUsername:
		return NewAppError(ErrCodeInvalidUsername, "Invalid username format")
	case service.ErrInvalidEmail:
		return NewAppError(ErrCodeInvalidEmail, "Invalid email format")
	case service.ErrWeakPassword:
		return NewAppError(ErrCodeWeakPassword, "Password is too weak")
	case service.ErrInvalidPassword:
		return NewAppError(ErrCodeInvalidPassword, "Invalid password")
	case service.ErrMeetingNotFound:
		return NewAppError(ErrCodeMeetingNotFound, "Meeting not found")
	case service.ErrInvalidInviteCode:
		return NewAppError(ErrCodeInvalidInviteCode, "Invalid invitation code")
	case service.ErrInviteCodeExpired:
		return NewAppError(ErrCodeInviteCodeExpired, "Invitation code has expired")
	case service.ErrMeetingNotActive:
		return NewAppError(ErrCodeMeetingNotActive, "Meeting is not active")
	}

	// Return nil to let MapServiceError handle string matching
	// This prevents infinite recursion
	return nil
}



