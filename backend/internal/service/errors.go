package service

import "errors"

var (
	ErrUserNotFound            = errors.New("用户不存在")
	ErrInvalidEmail            = errors.New("邮箱格式无效")
	ErrInvalidUsername         = errors.New("用户名格式无效")
	ErrWeakPassword            = errors.New("密码强度不足")
	ErrUserAlreadyExists       = errors.New("用户已存在")
	ErrInvalidPassword         = errors.New("密码无效")
	ErrMeetingNotFound         = errors.New("会议不存在")
	ErrInvalidInviteCode       = errors.New("邀请码无效")
	ErrInviteCodeExpired       = errors.New("邀请码已过期")
	ErrMeetingNotActive        = errors.New("会议未激活")
	ErrUserRemovedFromMeeting   = errors.New("您已被移除此会议，无法再次加入")
)
