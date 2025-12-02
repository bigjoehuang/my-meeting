package config

import (
	"fmt"

	"gorm.io/driver/mysql"
	"gorm.io/gorm"
	gormLogger "gorm.io/gorm/logger"
	"meeting-app/internal/logger"
)

// LoadDatabaseConfig loads database configuration from unified config
func LoadDatabaseConfig() *DatabaseConfig {
	cfg := GetConfig()
	return &cfg.Database
}

// ConnectDatabase creates a GORM database connection
// Only supports MySQL
func ConnectDatabase(config *DatabaseConfig) (*gorm.DB, error) {
	// MySQL DSN格式: user:password@tcp(host:port)/dbname?charset=utf8mb4&parseTime=True&loc=Local
	dsn := fmt.Sprintf("%s:%s@tcp(%s:%d)/%s?charset=utf8mb4&parseTime=True&loc=Local",
		config.User, config.Password, config.Host, config.Port, config.DBName)

	// 打开数据库连接
	db, err := gorm.Open(mysql.Open(dsn), &gorm.Config{
		Logger: gormLogger.Default.LogMode(gormLogger.Info), // 设置日志级别
	})
	if err != nil {
		return nil, fmt.Errorf("failed to connect to database: %w", err)
	}

	// 配置连接池
	sqlDB, err := db.DB()
	if err != nil {
		return nil, fmt.Errorf("failed to get underlying sql.DB: %w", err)
	}

	// 设置连接池参数
	sqlDB.SetMaxOpenConns(25)                 // 最大打开连接数
	sqlDB.SetMaxIdleConns(25)                 // 最大空闲连接数
	sqlDB.SetConnMaxLifetime(0)               // 连接最大生存时间（0表示不限制）

	// 测试连接
	if err := sqlDB.Ping(); err != nil {
		return nil, fmt.Errorf("failed to ping database: %w", err)
	}

	logger.WithFields(map[string]interface{}{
		"type":     "mysql",
		"host":     config.Host,
		"port":     config.Port,
		"database": config.DBName,
	}).Info("Successfully connected to database with GORM")
	return db, nil
}
