package service

import (
	"meeting-app/internal/app"
)

// ServiceFactory holds all service instances
type ServiceFactory struct {
	UserService      UserService
	MeetingService   MeetingService
	ChatService      ChatService
	RecordingService RecordingService
}

// NewServiceFactory creates a new service factory with all services initialized
func NewServiceFactory(db *app.Database) *ServiceFactory {
	return &ServiceFactory{
		UserService:      NewUserService(db.UserRepository),
		MeetingService:   NewMeetingService(db.MeetingRepository, db.UserRepository),
		ChatService:      NewChatService(db.ChatRepository, db.MeetingRepository, db.UserRepository),
		RecordingService: NewRecordingService(db.RecordingRepository, db.MeetingRepository, db.UserRepository),
	}
}
