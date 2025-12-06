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
		return NewAppError(ErrCodeUserNotFound, "用户不存在")
	case service.ErrUserAlreadyExists:
		return NewAppError(ErrCodeUserAlreadyExists, "用户已存在")
	case service.ErrInvalidUsername:
		return NewAppError(ErrCodeInvalidUsername, "用户名格式无效")
	case service.ErrInvalidEmail:
		return NewAppError(ErrCodeInvalidEmail, "邮箱格式无效")
	case service.ErrWeakPassword:
		return NewAppError(ErrCodeWeakPassword, "密码强度不足")
	case service.ErrInvalidPassword:
		return NewAppError(ErrCodeInvalidPassword, "密码无效")
	case service.ErrMeetingNotFound:
		return NewAppError(ErrCodeMeetingNotFound, "会议不存在")
	case service.ErrInvalidInviteCode:
		return NewAppError(ErrCodeInvalidInviteCode, "邀请码无效")
	case service.ErrInviteCodeExpired:
		return NewAppError(ErrCodeInviteCodeExpired, "邀请码已过期")
	case service.ErrMeetingNotActive:
		return NewAppError(ErrCodeMeetingNotActive, "会议未激活")
	case service.ErrUserRemovedFromMeeting:
		return NewAppError(ErrCodeUserRemovedFromMeeting, "您已被移除此会议，无法再次加入")
	}

	// Return nil to let MapServiceError handle string matching
	// This prevents infinite recursion
	return nil
}



