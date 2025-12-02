package config

import (
	"fmt"

	"gorm.io/driver/mysql"
	"gorm.io/gorm"
)

// LoadDatabaseConfig loads database configuration from unified config
func LoadDatabaseConfig() *DatabaseConfig {
	cfg := GetConfig()
	return &cfg.Database
}

// ConnectDatabase creates a GORM database connection
// Only supports MySQL
func ConnectDatabase(config *DatabaseConfig) (*gorm.DB, error) {
	// 验证数据库类型
	if config.Type != "" && config.Type != "mysql" {
		return nil, fmt.Errorf("unsupported database type: %s, only MySQL is supported", config.Type)
	}

	// MySQL DSN格式: user:password@tcp(host:port)/dbname?charset=utf8mb4&parseTime=True&loc=Local
	dsn := fmt.Sprintf("%s:%s@tcp(%s:%d)/%s?charset=utf8mb4&parseTime=True&loc=Local",
		config.User, config.Password, config.Host, config.Port, config.DBName)

	// 打开数据库连接
	// 完全禁用 GORM 日志记录器（设置为 nil），避免日志记录器导致的栈溢出问题
	// 这是最彻底的解决方案，确保 GORM 不会记录任何 SQL 查询，从而避免递归调用
	db, err := gorm.Open(mysql.Open(dsn), &gorm.Config{
		Logger: nil, // 完全禁用日志记录器，避免递归问题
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

	// 连接成功，不记录日志以避免可能的递归问题
	// 连接信息可以通过其他方式（如健康检查端点）获取
	return db, nil
}
