package app

import (
	"meeting-app/internal/config"
	"meeting-app/internal/logger"
	"meeting-app/internal/repository"

	"gorm.io/gorm"
)

// Database holds all the database connections and repositories
type Database struct {
	DB *gorm.DB

	// Repositories
	UserRepository      repository.UserRepository
	MeetingRepository   repository.MeetingRepository
	ChatRepository      repository.ChatRepository
	RecordingRepository repository.RecordingRepository
}

// InitDatabase initializes the database connection and repositories
func InitDatabase() (*Database, error) {
	// Load database configuration
	dbConfig := config.LoadDatabaseConfig()

	// Connect to database using GORM
	gormDB, err := config.ConnectDatabase(dbConfig)
	if err != nil {
		return nil, err
	}

	// Initialize repositories with GORM DB
	userRepo := repository.NewUserRepository(gormDB)
	meetingRepo := repository.NewMeetingRepository(gormDB)
	chatRepo := repository.NewChatRepository(gormDB)
	recordingRepo := repository.NewRecordingRepository(gormDB)

	// Create database instance
	database := &Database{
		DB:                  gormDB,
		UserRepository:      userRepo,
		MeetingRepository:   meetingRepo,
		ChatRepository:      chatRepo,
		RecordingRepository: recordingRepo,
	}

	logger.Info("Database initialized successfully with GORM")
	return database, nil
}

// Close closes the database connection
func (db *Database) Close() error {
	if db.DB != nil {
		sqlDB, err := db.DB.DB()
		if err != nil {
			return err
		}
		return sqlDB.Close()
	}
	return nil
}
