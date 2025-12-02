package config

import (
	"database/sql"
	"fmt"
	"time"

	_ "github.com/go-sql-driver/mysql"
	_ "github.com/lib/pq"
	"meeting-app/internal/logger"
)

// LoadDatabaseConfig loads database configuration from unified config
func LoadDatabaseConfig() *DatabaseConfig {
	cfg := GetConfig()
	return &cfg.Database
}

// ConnectDatabase creates a database connection pool
// Supports both PostgreSQL and MySQL
func ConnectDatabase(config *DatabaseConfig) (*sql.DB, error) {
	var db *sql.DB
	var err error
	var driverName string
	var connStr string

	// Determine database type (default to postgres if not specified)
	dbType := config.Type
	if dbType == "" {
		dbType = "postgres"
	}

	switch dbType {
	case "mysql":
		// MySQL connection string format: user:password@tcp(host:port)/dbname?parseTime=true&loc=Local
		connStr = fmt.Sprintf("%s:%s@tcp(%s:%d)/%s?parseTime=true&loc=Local",
			config.User, config.Password, config.Host, config.Port, config.DBName)
		driverName = "mysql"
	case "postgres", "postgresql":
		// PostgreSQL connection string format
		connStr = fmt.Sprintf("host=%s port=%d user=%s password=%s dbname=%s sslmode=%s",
			config.Host, config.Port, config.User, config.Password, config.DBName, config.SSLMode)
		driverName = "postgres"
	default:
		return nil, fmt.Errorf("unsupported database type: %s (supported: postgres, mysql)", dbType)
	}

	// Open database connection
	db, err = sql.Open(driverName, connStr)
	if err != nil {
		return nil, fmt.Errorf("failed to open database: %w", err)
	}

	// Configure connection pool
	db.SetMaxOpenConns(25)                 // Maximum number of open connections
	db.SetMaxIdleConns(25)                 // Maximum number of idle connections
	db.SetConnMaxLifetime(5 * time.Minute) // Maximum lifetime of a connection

	// Test the connection
	if err := db.Ping(); err != nil {
		return nil, fmt.Errorf("failed to ping database: %w", err)
	}

	logger.WithFields(map[string]interface{}{
		"type":     dbType,
		"host":     config.Host,
		"port":     config.Port,
		"database": config.DBName,
	}).Info("Successfully connected to database")
	return db, nil
}
