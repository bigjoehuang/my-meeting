package errors

// ErrorCode represents application-specific error codes
type ErrorCode string

const (
	// General errors (1000-1999)
	ErrCodeInternalServer     ErrorCode = "INTERNAL_SERVER_ERROR"
	ErrCodeInvalidRequest     ErrorCode = "INVALID_REQUEST"
	ErrCodeUnauthorized       ErrorCode = "UNAUTHORIZED"
	ErrCodeForbidden          ErrorCode = "FORBIDDEN"
	ErrCodeNotFound           ErrorCode = "NOT_FOUND"
	ErrCodeValidationFailed   ErrorCode = "VALIDATION_FAILED"
	ErrCodeBadRequest         ErrorCode = "BAD_REQUEST"

	// Authentication errors (2000-2099)
	ErrCodeInvalidCredentials ErrorCode = "INVALID_CREDENTIALS"
	ErrCodeTokenExpired       ErrorCode = "TOKEN_EXPIRED"
	ErrCodeTokenInvalid       ErrorCode = "TOKEN_INVALID"
	ErrCodeTokenMissing       ErrorCode = "TOKEN_MISSING"

	// User errors (2100-2199)
	ErrCodeUserNotFound       ErrorCode = "USER_NOT_FOUND"
	ErrCodeUserAlreadyExists  ErrorCode = "USER_ALREADY_EXISTS"
	ErrCodeInvalidUsername    ErrorCode = "INVALID_USERNAME"
	ErrCodeInvalidEmail       ErrorCode = "INVALID_EMAIL"
	ErrCodeWeakPassword       ErrorCode = "WEAK_PASSWORD"
	ErrCodeInvalidPassword    ErrorCode = "INVALID_PASSWORD"

	// Meeting errors (2200-2299)
	ErrCodeMeetingNotFound    ErrorCode = "MEETING_NOT_FOUND"
	ErrCodeMeetingNotActive   ErrorCode = "MEETING_NOT_ACTIVE"
	ErrCodeMeetingFull        ErrorCode = "MEETING_FULL"
	ErrCodeUserInOtherMeeting ErrorCode = "USER_IN_OTHER_MEETING"
	ErrCodeNotHost            ErrorCode = "NOT_HOST"
	ErrCodeCannotModifySelf   ErrorCode = "CANNOT_MODIFY_SELF"
	ErrCodeHostMustEndMeeting ErrorCode = "HOST_MUST_END_MEETING"

	// Invitation errors (2300-2399)
	ErrCodeInvalidInviteCode  ErrorCode = "INVALID_INVITE_CODE"
	ErrCodeInviteCodeExpired  ErrorCode = "INVITE_CODE_EXPIRED"
	ErrCodeInviteCodeUsed     ErrorCode = "INVITE_CODE_USED"

	// Participant errors (2400-2499)
	ErrCodeParticipantNotFound ErrorCode = "PARTICIPANT_NOT_FOUND"
	ErrCodeAlreadyParticipant ErrorCode = "ALREADY_PARTICIPANT"

	// Chat errors (2500-2599)
	ErrCodeMessageNotFound    ErrorCode = "MESSAGE_NOT_FOUND"
	ErrCodeMessageSendFailed  ErrorCode = "MESSAGE_SEND_FAILED"
	ErrCodeInvalidMessageType ErrorCode = "INVALID_MESSAGE_TYPE"

	// Recording errors (2600-2699)
	ErrCodeRecordingNotFound  ErrorCode = "RECORDING_NOT_FOUND"
	ErrCodeRecordingFailed    ErrorCode = "RECORDING_FAILED"
)

// ErrorCodeInfo contains metadata about an error code
type ErrorCodeInfo struct {
	Code        ErrorCode
	HTTPStatus  int
	Description string
}

// GetErrorCodeInfo returns information about an error code
func GetErrorCodeInfo(code ErrorCode) ErrorCodeInfo {
	info, exists := errorCodeMap[code]
	if !exists {
		return ErrorCodeInfo{
			Code:        ErrCodeInternalServer,
			HTTPStatus:  500,
			Description: "Internal server error",
		}
	}
	return info
}

var errorCodeMap = map[ErrorCode]ErrorCodeInfo{
	// General errors
	ErrCodeInternalServer: {
		Code:        ErrCodeInternalServer,
		HTTPStatus:  500,
		Description: "Internal server error",
	},
	ErrCodeInvalidRequest: {
		Code:        ErrCodeInvalidRequest,
		HTTPStatus:  400,
		Description: "Invalid request",
	},
	ErrCodeUnauthorized: {
		Code:        ErrCodeUnauthorized,
		HTTPStatus:  401,
		Description: "Unauthorized",
	},
	ErrCodeForbidden: {
		Code:        ErrCodeForbidden,
		HTTPStatus:  403,
		Description: "Forbidden",
	},
	ErrCodeNotFound: {
		Code:        ErrCodeNotFound,
		HTTPStatus:  404,
		Description: "Resource not found",
	},
	ErrCodeValidationFailed: {
		Code:        ErrCodeValidationFailed,
		HTTPStatus:  400,
		Description: "Validation failed",
	},
	ErrCodeBadRequest: {
		Code:        ErrCodeBadRequest,
		HTTPStatus:  400,
		Description: "Bad request",
	},

	// Authentication errors
	ErrCodeInvalidCredentials: {
		Code:        ErrCodeInvalidCredentials,
		HTTPStatus:  401,
		Description: "Invalid credentials",
	},
	ErrCodeTokenExpired: {
		Code:        ErrCodeTokenExpired,
		HTTPStatus:  401,
		Description: "Token expired",
	},
	ErrCodeTokenInvalid: {
		Code:        ErrCodeTokenInvalid,
		HTTPStatus:  401,
		Description: "Invalid token",
	},
	ErrCodeTokenMissing: {
		Code:        ErrCodeTokenMissing,
		HTTPStatus:  401,
		Description: "Token missing",
	},

	// User errors
	ErrCodeUserNotFound: {
		Code:        ErrCodeUserNotFound,
		HTTPStatus:  404,
		Description: "User not found",
	},
	ErrCodeUserAlreadyExists: {
		Code:        ErrCodeUserAlreadyExists,
		HTTPStatus:  409,
		Description: "User already exists",
	},
	ErrCodeInvalidUsername: {
		Code:        ErrCodeInvalidUsername,
		HTTPStatus:  400,
		Description: "Invalid username format",
	},
	ErrCodeInvalidEmail: {
		Code:        ErrCodeInvalidEmail,
		HTTPStatus:  400,
		Description: "Invalid email format",
	},
	ErrCodeWeakPassword: {
		Code:        ErrCodeWeakPassword,
		HTTPStatus:  400,
		Description: "Password is too weak",
	},
	ErrCodeInvalidPassword: {
		Code:        ErrCodeInvalidPassword,
		HTTPStatus:  401,
		Description: "Invalid password",
	},

	// Meeting errors
	ErrCodeMeetingNotFound: {
		Code:        ErrCodeMeetingNotFound,
		HTTPStatus:  404,
		Description: "Meeting not found",
	},
	ErrCodeMeetingNotActive: {
		Code:        ErrCodeMeetingNotActive,
		HTTPStatus:  400,
		Description: "Meeting is not active",
	},
	ErrCodeMeetingFull: {
		Code:        ErrCodeMeetingFull,
		HTTPStatus:  400,
		Description: "Meeting has reached maximum participants",
	},
	ErrCodeUserInOtherMeeting: {
		Code:        ErrCodeUserInOtherMeeting,
		HTTPStatus:  400,
		Description: "User is already in another meeting",
	},
	ErrCodeNotHost: {
		Code:        ErrCodeNotHost,
		HTTPStatus:  403,
		Description: "Only the host can perform this action",
	},
	ErrCodeCannotModifySelf: {
		Code:        ErrCodeCannotModifySelf,
		HTTPStatus:  400,
		Description: "Cannot modify yourself",
	},
	ErrCodeHostMustEndMeeting: {
		Code:        ErrCodeHostMustEndMeeting,
		HTTPStatus:  400,
		Description: "Host must end the meeting before leaving",
	},

	// Invitation errors
	ErrCodeInvalidInviteCode: {
		Code:        ErrCodeInvalidInviteCode,
		HTTPStatus:  400,
		Description: "Invalid invitation code",
	},
	ErrCodeInviteCodeExpired: {
		Code:        ErrCodeInviteCodeExpired,
		HTTPStatus:  400,
		Description: "Invitation code has expired",
	},
	ErrCodeInviteCodeUsed: {
		Code:        ErrCodeInviteCodeUsed,
		HTTPStatus:  400,
		Description: "Invitation code has been used",
	},

	// Participant errors
	ErrCodeParticipantNotFound: {
		Code:        ErrCodeParticipantNotFound,
		HTTPStatus:  404,
		Description: "Participant not found",
	},
	ErrCodeAlreadyParticipant: {
		Code:        ErrCodeAlreadyParticipant,
		HTTPStatus:  400,
		Description: "User is already a participant",
	},

	// Chat errors
	ErrCodeMessageNotFound: {
		Code:        ErrCodeMessageNotFound,
		HTTPStatus:  404,
		Description: "Message not found",
	},
	ErrCodeMessageSendFailed: {
		Code:        ErrCodeMessageSendFailed,
		HTTPStatus:  500,
		Description: "Failed to send message",
	},
	ErrCodeInvalidMessageType: {
		Code:        ErrCodeInvalidMessageType,
		HTTPStatus:  400,
		Description: "Invalid message type",
	},

	// Recording errors
	ErrCodeRecordingNotFound: {
		Code:        ErrCodeRecordingNotFound,
		HTTPStatus:  404,
		Description: "Recording not found",
	},
	ErrCodeRecordingFailed: {
		Code:        ErrCodeRecordingFailed,
		HTTPStatus:  500,
		Description: "Recording failed",
	},
}





