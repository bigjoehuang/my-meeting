package app

import (
	"meeting-app/internal/config"
	appLogger "meeting-app/internal/logger"
	"meeting-app/internal/repository"

	"gorm.io/gorm"
	gormLogger "gorm.io/gorm/logger"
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

	// 根据配置决定是否启用SQL日志
	if dbConfig.EnableSQLLog {
		// 配置 GORM logger 以显示 SQL 语句
		// 使用 Info 级别显示所有 SQL 查询
		gormLoggerInstance := appLogger.NewGormLogger(gormLogger.Info)
		gormDB.Logger = gormLoggerInstance.LogMode(gormLogger.Info)
	} else {
		// 禁用SQL日志：使用 Silent 模式而不是 nil，避免 nil pointer dereference
		gormLoggerInstance := appLogger.NewGormLogger(gormLogger.Silent)
		gormDB.Logger = gormLoggerInstance.LogMode(gormLogger.Silent)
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

	// 数据库初始化成功，不记录日志以避免可能的递归问题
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
