package main

import (
	"log"

	"meeting-app/internal/app"
	"meeting-app/internal/config"
	"meeting-app/internal/handler"
	"meeting-app/internal/service"

	"github.com/gin-gonic/gin"
)

func main() {
	// Load configuration
	cfg, err := config.LoadConfig("")
	if err != nil {
		log.Fatalf("Failed to load configuration: %v", err)
	}

	// Set Gin mode from config
	gin.SetMode(cfg.Server.Mode)

	// Initialize database
	database, err := app.InitDatabase()
	if err != nil {
		log.Fatalf("Failed to initialize database: %v", err)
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
	log.Printf("Server starting on port %s (mode: %s)", port, cfg.Server.Mode)
	if err := router.Run(":" + port); err != nil {
		log.Fatalf("Failed to start server: %v", err)
	}
}
