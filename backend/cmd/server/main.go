package main

import (
	"log"
	"net/http"

	"meeting-app/internal/app"
	"meeting-app/internal/handler"
	"meeting-app/internal/service"

	"github.com/gin-gonic/gin"
)

func main() {
	// Set Gin to release mode in production
	gin.SetMode(gin.DebugMode)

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

	// Define a simple root route
	router.GET("/", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{
			"message": "Welcome to Meeting App Backend API",
			"status":  "success",
		})
	})

	// Start server
	port := "8080"
	log.Printf("Server starting on port %s", port)
	if err := router.Run(":" + port); err != nil {
		log.Fatalf("Failed to start server: %v", err)
	}
}
