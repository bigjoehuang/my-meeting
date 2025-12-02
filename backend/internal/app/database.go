package app

import (
	"database/sql"

	"meeting-app/internal/config"
	"meeting-app/internal/logger"
	"meeting-app/internal/repository"
)

// Database holds all the database connections and repositories
type Database struct {
	Connection *sql.DB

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

	// Connect to database
	dbConn, err := config.ConnectDatabase(dbConfig)
	if err != nil {
		return nil, err
	}

	// Initialize repositories
	userRepo := repository.NewUserRepository(dbConn)
	meetingRepo := repository.NewMeetingRepository(dbConn)
	chatRepo := repository.NewChatRepository(dbConn)
	recordingRepo := repository.NewRecordingRepository(dbConn)

	// Create database instance
	database := &Database{
		Connection:          dbConn,
		UserRepository:      userRepo,
		MeetingRepository:   meetingRepo,
		ChatRepository:      chatRepo,
		RecordingRepository: recordingRepo,
	}

	logger.Info("Database initialized successfully")
	return database, nil
}

// Close closes the database connection
func (db *Database) Close() error {
	if db.Connection != nil {
		return db.Connection.Close()
	}
	return nil
}
