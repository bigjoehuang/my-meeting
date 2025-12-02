package handler

import (
	"github.com/gin-gonic/gin"

	"meeting-app/internal/middleware"
	"meeting-app/internal/service"
	"meeting-app/internal/signaling"
)

// RegisterRoutes registers all API routes
func RegisterRoutes(router *gin.Engine, services *service.ServiceFactory) {
	// Initialize auth middleware
	middleware.InitAuth()

	// Apply global middlewares
	router.Use(middleware.LoggerMiddleware())      // Request logging
	router.Use(middleware.CORSMiddleware())        // CORS support
	router.Use(middleware.ErrorHandlerMiddleware()) // Unified error handling

	// Create signaling hub with chat and meeting services
	// Use the SFU instance from service factory
	signalingHub := signaling.NewHub(services.ChatService, services.MeetingService)
	signalingHub.SetSFU(services.SFU) // Set SFU instance
	go signalingHub.Run()

	// Create handlers
	userHandler := NewUserHandler(services.UserService)
	meetingHandler := NewMeetingHandler(services.MeetingService, services.ChatService, services.UserService, signalingHub)
	chatHandler := NewChatHandler(services.ChatService)
	recordingHandler := NewRecordingHandler(services.RecordingService)

	// Public routes (no authentication required)
	apiV1 := router.Group("/api/v1")
	{
		// User routes (public)
		userGroup := apiV1.Group("/users")
		{
			userGroup.POST("/register", userHandler.Register)
			userGroup.POST("/login", userHandler.Login)
		}
	}

	// Protected routes (authentication required)
	apiV1Auth := router.Group("/api/v1")
	apiV1Auth.Use(middleware.AuthMiddleware())
	{
		// User routes (protected)
		userGroup := apiV1Auth.Group("/users")
		{
			userGroup.GET("/:id", userHandler.GetUserProfile)
		}

		// Meeting routes (protected)
		meetingGroup := apiV1Auth.Group("/meetings")
		{
			meetingGroup.POST("", meetingHandler.CreateMeeting)
			meetingGroup.POST("/join", meetingHandler.JoinMeeting) // Must be before /:id routes
			meetingGroup.POST("/leave", meetingHandler.LeaveMeeting) // Must be before /:id routes
			meetingGroup.GET("/:id", meetingHandler.GetMeeting)
			meetingGroup.POST("/:id/end", meetingHandler.EndMeeting) // End meeting (host only)
			meetingGroup.POST("/:id/invitations", meetingHandler.CreateInvitation)
			meetingGroup.GET("/:id/participants", meetingHandler.GetMeetingParticipants)
			meetingGroup.POST("/:id/participants/mute", meetingHandler.ControlParticipantMute) // Control participant mute (host only)
			meetingGroup.POST("/:id/participants/remove", meetingHandler.RemoveParticipant)     // Remove participant (host only)
			meetingGroup.POST("/:id/transfer-host", meetingHandler.TransferHost)                // Transfer host role (host only)
			meetingGroup.GET("/:id/recordings", recordingHandler.GetRecordings)
			meetingGroup.GET("/:id/recordings/:recordingId", recordingHandler.GetRecording)
			meetingGroup.POST("/:id/recordings/start", recordingHandler.StartRecording)   // Start recording (host only)
			meetingGroup.POST("/:id/recordings/stop", recordingHandler.StopRecording)     // Stop recording (host only)
			meetingGroup.GET("/:id/recordings/status", recordingHandler.GetRecordingStatus) // Get recording status
			meetingGroup.GET("/user/active", meetingHandler.GetUserActiveMeeting)
		}

		// Chat routes (protected)
		chatGroup := apiV1Auth.Group("/meetings/:id")
		{
			chatGroup.POST("/messages", chatHandler.SendMessage)
			chatGroup.GET("/messages", chatHandler.GetMessages)
			chatGroup.DELETE("/messages/:messageId", chatHandler.DeleteMessage)
		}
	}

	// WebSocket signaling route (no auth group, handles auth internally)
	router.GET("/signaling/ws", gin.WrapH(signaling.HandleWebSocket(signalingHub)))
}
