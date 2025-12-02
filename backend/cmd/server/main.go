package main

import (
	"meeting-app/internal/app"
	"meeting-app/internal/config"
	"meeting-app/internal/handler"
	"meeting-app/internal/logger"
	"meeting-app/internal/service"

	"github.com/gin-gonic/gin"
)

func main() {
	// Load configuration
	cfg, err := config.LoadConfig("")
	if err != nil {
		// Use standard log for fatal errors before logger is initialized
		panic("Failed to load configuration: " + err.Error())
	}

	// Initialize structured logger
	logger.InitLogger(cfg.Log.Level, cfg.Log.Format)
	logger.WithFields(map[string]interface{}{
		"level":  cfg.Log.Level,
		"format": cfg.Log.Format,
	}).Info("Logger initialized")

	// Set Gin mode from config
	gin.SetMode(cfg.Server.Mode)

	// Initialize database
	database, err := app.InitDatabase()
	if err != nil {
		logger.Fatalf("Failed to initialize database: %v", err)
	}
	defer database.Close()

	// Create Gin router
	router := gin.Default()

	// Create service factory
	services := service.NewServiceFactory(database)

	// Register API routes
	handler.RegisterRoutes(router, services)

	// Start server
	port := cfg.Server.Port
	logger.WithFields(map[string]interface{}{
		"port": port,
		"mode": cfg.Server.Mode,
	}).Info("Server starting")
	
	if err := router.Run(":" + port); err != nil {
		logger.Fatalf("Failed to start server: %v", err)
	}
}
