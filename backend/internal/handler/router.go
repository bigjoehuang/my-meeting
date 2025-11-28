package handler

import (
	"github.com/gin-gonic/gin"

	"meeting-app/internal/service"
)

// RegisterRoutes registers all API routes
func RegisterRoutes(router *gin.Engine, services *service.ServiceFactory) {
	// Create handlers
	userHandler := NewUserHandler(services.UserService)
	meetingHandler := NewMeetingHandler(services.MeetingService)
	chatHandler := NewChatHandler(services.ChatService)
	recordingHandler := NewRecordingHandler(services.RecordingService)

	// User routes
	userGroup := router.Group("/api/v1/users")
	{
		userGroup.POST("/register", userHandler.Register)
		userGroup.POST("/login", userHandler.Login)
		userGroup.GET("/:id", userHandler.GetUserProfile)
	}

	// Meeting routes
	meetingGroup := router.Group("/api/v1/meetings")
	{
		meetingGroup.POST("", meetingHandler.CreateMeeting)
		meetingGroup.GET("/:id", meetingHandler.GetMeeting)
		meetingGroup.POST("/:id/invitations", meetingHandler.CreateInvitation)
		meetingGroup.POST("/:id/join", meetingHandler.JoinMeeting)
		meetingGroup.GET("/:id/participants", meetingHandler.GetMeetingParticipants)
		meetingGroup.GET("/:id/recordings", recordingHandler.GetRecordings)
		meetingGroup.GET("/:id/recordings/:recordingId", recordingHandler.GetRecording)
	}

	// Chat routes
	router.POST("/api/v1/meetings/:id/messages", chatHandler.SendMessage)
	router.GET("/api/v1/meetings/:id/messages", chatHandler.GetMessages)
	router.DELETE("/api/v1/meetings/:id/messages/:messageId", chatHandler.DeleteMessage)
}
