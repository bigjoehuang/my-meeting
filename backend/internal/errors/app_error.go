package errors

import (
	"fmt"
	"net/http"
)

// AppError represents an application error with code and message
type AppError struct {
	Code       ErrorCode `json:"code"`
	Message    string    `json:"message"`
	HTTPStatus int       `json:"-"`
	Details    string    `json:"details,omitempty"`
	Err        error     `json:"-"`
}

// Error implements the error interface
func (e *AppError) Error() string {
	if e.Details != "" {
		return fmt.Sprintf("%s: %s", e.Message, e.Details)
	}
	return e.Message
}

// Unwrap returns the underlying error
func (e *AppError) Unwrap() error {
	return e.Err
}

// NewAppError creates a new application error
func NewAppError(code ErrorCode, message string) *AppError {
	info := GetErrorCodeInfo(code)
	return &AppError{
		Code:       code,
		Message:    message,
		HTTPStatus: info.HTTPStatus,
	}
}

// NewAppErrorWithDetails creates a new application error with details
func NewAppErrorWithDetails(code ErrorCode, message, details string) *AppError {
	info := GetErrorCodeInfo(code)
	return &AppError{
		Code:       code,
		Message:    message,
		HTTPStatus: info.HTTPStatus,
		Details:    details,
	}
}

// NewAppErrorWithError creates a new application error wrapping an existing error
func NewAppErrorWithError(code ErrorCode, message string, err error) *AppError {
	info := GetErrorCodeInfo(code)
	return &AppError{
		Code:       code,
		Message:    message,
		HTTPStatus: info.HTTPStatus,
		Err:        err,
		Details:    err.Error(),
	}
}

// ToResponse converts AppError to ErrorResponse format
func (e *AppError) ToResponse() ErrorResponse {
	return ErrorResponse{
		Code:    string(e.Code),
		Message: e.Message,
		Details: e.Details,
	}
}

// ErrorResponse represents the standardized error response format
type ErrorResponse struct {
	Code    string `json:"code"`
	Message string `json:"message"`
	Details string `json:"details,omitempty"`
}

// SuccessResponse represents the standardized success response format
type SuccessResponse struct {
	Code    int         `json:"code"`
	Message string      `json:"message"`
	Data    interface{} `json:"data,omitempty"`
}

// MapServiceError maps service layer errors to AppError using string matching
// This is a fallback when direct error comparison is not possible
func MapServiceError(err error) *AppError {
	if err == nil {
		return nil
	}

	// Check if it's already an AppError
	if appErr, ok := err.(*AppError); ok {
		return appErr
	}

	// Try to use the service error mapper first
	appErr := MapServiceErrorToAppError(err)
	if appErr != nil && appErr.Code != ErrCodeInternalServer {
		return appErr
	}

	// Fallback to string matching for other errors
	errStr := err.Error()
	
	switch {
	case contains(errStr, "user not found"):
		return NewAppError(ErrCodeUserNotFound, "User not found")
	case contains(errStr, "user already exists"):
		return NewAppError(ErrCodeUserAlreadyExists, "User already exists")
	case contains(errStr, "invalid username"):
		return NewAppError(ErrCodeInvalidUsername, "Invalid username format")
	case contains(errStr, "invalid email"):
		return NewAppError(ErrCodeInvalidEmail, "Invalid email format")
	case contains(errStr, "password is too weak"):
		return NewAppError(ErrCodeWeakPassword, "Password is too weak")
	case contains(errStr, "invalid password"):
		return NewAppError(ErrCodeInvalidPassword, "Invalid password")
	case contains(errStr, "meeting not found"):
		return NewAppError(ErrCodeMeetingNotFound, "Meeting not found")
	case contains(errStr, "meeting is not active"):
		return NewAppError(ErrCodeMeetingNotActive, "Meeting is not active")
	case contains(errStr, "invalid invitation code"):
		return NewAppError(ErrCodeInvalidInviteCode, "Invalid invitation code")
	case contains(errStr, "invitation code has expired"):
		return NewAppError(ErrCodeInviteCodeExpired, "Invitation code has expired")
	case contains(errStr, "user is already in another meeting"):
		return NewAppError(ErrCodeUserInOtherMeeting, "User is already in another meeting")
	case contains(errStr, "meeting has reached maximum participants"):
		return NewAppError(ErrCodeMeetingFull, "Meeting has reached maximum participants")
	case contains(errStr, "only the host"):
		return NewAppError(ErrCodeNotHost, "Only the host can perform this action")
	case contains(errStr, "cannot"):
		if contains(errStr, "yourself") || contains(errStr, "your own") {
			return NewAppError(ErrCodeCannotModifySelf, "Cannot modify yourself")
		}
	case contains(errStr, "foreign key constraint fails"):
		// 处理外键约束错误
		if contains(errStr, "user_id") && contains(errStr, "users") {
			return NewAppError(ErrCodeUserNotFound, "User not found")
		}
		if contains(errStr, "meeting_id") && contains(errStr, "meetings") {
			return NewAppError(ErrCodeMeetingNotFound, "Meeting not found")
		}
		return NewAppError(ErrCodeBadRequest, "Invalid reference: referenced record does not exist")
	case contains(errStr, "Error 1452"):
		// MySQL 外键约束错误代码
		if contains(errStr, "user_id") && contains(errStr, "users") {
			return NewAppError(ErrCodeUserNotFound, "User not found")
		}
		if contains(errStr, "meeting_id") && contains(errStr, "meetings") {
			return NewAppError(ErrCodeMeetingNotFound, "Meeting not found")
		}
		return NewAppError(ErrCodeBadRequest, "Invalid reference: referenced record does not exist")
	}

	// Default to internal server error
	return NewAppErrorWithError(ErrCodeInternalServer, "Internal server error", err)
}

// contains checks if a string contains a substring (case-insensitive)
func contains(s, substr string) bool {
	if len(s) < len(substr) {
		return false
	}
	for i := 0; i <= len(s)-len(substr); i++ {
		if s[i:i+len(substr)] == substr {
			return true
		}
	}
	return false
}

// HandleError handles an error and returns appropriate HTTP response
func HandleError(err error) (int, ErrorResponse) {
	appErr := MapServiceError(err)
	return appErr.HTTPStatus, appErr.ToResponse()
}

// NewSuccessResponse creates a standardized success response
func NewSuccessResponse(message string, data interface{}) SuccessResponse {
	return SuccessResponse{
		Code:    http.StatusOK,
		Message: message,
		Data:    data,
	}
}

