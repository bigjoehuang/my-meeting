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
	ErrCodeUserRemovedFromMeeting ErrorCode = "USER_REMOVED_FROM_MEETING"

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
			Description: "服务器内部错误",
		}
	}
	return info
}

var errorCodeMap = map[ErrorCode]ErrorCodeInfo{
	// General errors
	ErrCodeInternalServer: {
		Code:        ErrCodeInternalServer,
		HTTPStatus:  500,
		Description: "服务器内部错误",
	},
	ErrCodeInvalidRequest: {
		Code:        ErrCodeInvalidRequest,
		HTTPStatus:  400,
		Description: "无效的请求",
	},
	ErrCodeUnauthorized: {
		Code:        ErrCodeUnauthorized,
		HTTPStatus:  401,
		Description: "用户未认证",
	},
	ErrCodeForbidden: {
		Code:        ErrCodeForbidden,
		HTTPStatus:  403,
		Description: "禁止访问",
	},
	ErrCodeNotFound: {
		Code:        ErrCodeNotFound,
		HTTPStatus:  404,
		Description: "资源不存在",
	},
	ErrCodeValidationFailed: {
		Code:        ErrCodeValidationFailed,
		HTTPStatus:  400,
		Description: "请求参数无效",
	},
	ErrCodeBadRequest: {
		Code:        ErrCodeBadRequest,
		HTTPStatus:  400,
		Description: "请求错误",
	},

	// Authentication errors
	ErrCodeInvalidCredentials: {
		Code:        ErrCodeInvalidCredentials,
		HTTPStatus:  401,
		Description: "用户名或密码错误",
	},
	ErrCodeTokenExpired: {
		Code:        ErrCodeTokenExpired,
		HTTPStatus:  401,
		Description: "令牌已过期",
	},
	ErrCodeTokenInvalid: {
		Code:        ErrCodeTokenInvalid,
		HTTPStatus:  401,
		Description: "无效的令牌",
	},
	ErrCodeTokenMissing: {
		Code:        ErrCodeTokenMissing,
		HTTPStatus:  401,
		Description: "缺少令牌",
	},

	// User errors
	ErrCodeUserNotFound: {
		Code:        ErrCodeUserNotFound,
		HTTPStatus:  404,
		Description: "用户不存在",
	},
	ErrCodeUserAlreadyExists: {
		Code:        ErrCodeUserAlreadyExists,
		HTTPStatus:  409,
		Description: "用户已存在",
	},
	ErrCodeInvalidUsername: {
		Code:        ErrCodeInvalidUsername,
		HTTPStatus:  400,
		Description: "用户名格式无效",
	},
	ErrCodeInvalidEmail: {
		Code:        ErrCodeInvalidEmail,
		HTTPStatus:  400,
		Description: "邮箱格式无效",
	},
	ErrCodeWeakPassword: {
		Code:        ErrCodeWeakPassword,
		HTTPStatus:  400,
		Description: "密码强度不足",
	},
	ErrCodeInvalidPassword: {
		Code:        ErrCodeInvalidPassword,
		HTTPStatus:  401,
		Description: "密码错误",
	},

	// Meeting errors
	ErrCodeMeetingNotFound: {
		Code:        ErrCodeMeetingNotFound,
		HTTPStatus:  404,
		Description: "会议不存在",
	},
	ErrCodeMeetingNotActive: {
		Code:        ErrCodeMeetingNotActive,
		HTTPStatus:  400,
		Description: "会议未激活",
	},
	ErrCodeMeetingFull: {
		Code:        ErrCodeMeetingFull,
		HTTPStatus:  400,
		Description: "会议人数已满",
	},
	ErrCodeUserInOtherMeeting: {
		Code:        ErrCodeUserInOtherMeeting,
		HTTPStatus:  400,
		Description: "用户已在其他会议中",
	},
	ErrCodeNotHost: {
		Code:        ErrCodeNotHost,
		HTTPStatus:  403,
		Description: "只有主持人可以执行此操作",
	},
	ErrCodeCannotModifySelf: {
		Code:        ErrCodeCannotModifySelf,
		HTTPStatus:  400,
		Description: "不能修改自己",
	},
	ErrCodeHostMustEndMeeting: {
		Code:        ErrCodeHostMustEndMeeting,
		HTTPStatus:  400,
		Description: "主持人必须先结束会议才能离开",
	},

	// Invitation errors
	ErrCodeInvalidInviteCode: {
		Code:        ErrCodeInvalidInviteCode,
		HTTPStatus:  400,
		Description: "邀请码无效",
	},
	ErrCodeInviteCodeExpired: {
		Code:        ErrCodeInviteCodeExpired,
		HTTPStatus:  400,
		Description: "邀请码已过期",
	},
	ErrCodeInviteCodeUsed: {
		Code:        ErrCodeInviteCodeUsed,
		HTTPStatus:  400,
		Description: "邀请码已被使用",
	},

	// Participant errors
	ErrCodeParticipantNotFound: {
		Code:        ErrCodeParticipantNotFound,
		HTTPStatus:  404,
		Description: "会议中未找到该参会者",
	},
	ErrCodeAlreadyParticipant: {
		Code:        ErrCodeAlreadyParticipant,
		HTTPStatus:  400,
		Description: "用户已是参会者",
	},
	ErrCodeUserRemovedFromMeeting: {
		Code:        ErrCodeUserRemovedFromMeeting,
		HTTPStatus:  403,
		Description: "您已被移除此会议，无法再次加入",
	},

	// Chat errors
	ErrCodeMessageNotFound: {
		Code:        ErrCodeMessageNotFound,
		HTTPStatus:  404,
		Description: "消息不存在",
	},
	ErrCodeMessageSendFailed: {
		Code:        ErrCodeMessageSendFailed,
		HTTPStatus:  500,
		Description: "发送消息失败",
	},
	ErrCodeInvalidMessageType: {
		Code:        ErrCodeInvalidMessageType,
		HTTPStatus:  400,
		Description: "无效的消息类型",
	},

	// Recording errors
	ErrCodeRecordingNotFound: {
		Code:        ErrCodeRecordingNotFound,
		HTTPStatus:  404,
		Description: "录制不存在",
	},
	ErrCodeRecordingFailed: {
		Code:        ErrCodeRecordingFailed,
		HTTPStatus:  500,
		Description: "录制失败",
	},
}





