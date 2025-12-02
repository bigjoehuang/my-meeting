package config

import (
	"database/sql"
	"fmt"
	"time"

	_ "github.com/lib/pq"
	"meeting-app/internal/logger"
)

// LoadDatabaseConfig loads database configuration from unified config
func LoadDatabaseConfig() *DatabaseConfig {
	cfg := GetConfig()
	return &cfg.Database
}

// ConnectDatabase creates a database connection pool
func ConnectDatabase(config *DatabaseConfig) (*sql.DB, error) {
	// Create connection string
	connStr := fmt.Sprintf("host=%s port=%d user=%s password=%s dbname=%s sslmode=%s",
		config.Host, config.Port, config.User, config.Password, config.DBName, config.SSLMode)

	// Open database connection
	db, err := sql.Open("postgres", connStr)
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
		"host":     config.Host,
		"port":     config.Port,
		"database": config.DBName,
	}).Info("Successfully connected to database")
	return db, nil
}
