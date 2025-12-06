package main

import (
	"context"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"meeting-app/internal/app"
	"meeting-app/internal/config"
	"meeting-app/internal/handler"
	"meeting-app/internal/logger"
	"meeting-app/internal/service"
	"meeting-app/internal/sfu"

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
		logger.Fatal("Failed to initialize database: ", err)
	}
	defer database.Close()

	// Create Gin router
	router := gin.Default()

	// Create SFU instance
	sfuInstance := sfu.NewSFU()

	// Create service factory
	services := service.NewServiceFactory(database, sfuInstance)

	// Register API routes
	handler.RegisterRoutes(router, services)

	// Create HTTP server
	port := cfg.Server.Port
	server := &http.Server{
		Addr:    ":" + port,
		Handler: router,
	}

	// Start server in a goroutine
	go func() {
		logger.WithFields(map[string]interface{}{
			"port": port,
			"mode": cfg.Server.Mode,
		}).Info("Server starting")
		
		if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			logger.Fatal("Failed to start server: ", err)
		}
	}()

	// Wait for interrupt signal to gracefully shutdown the server
	quit := make(chan os.Signal, 1)
	// SIGINT (Ctrl+C) and SIGTERM (kill command)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit

	logger.Info("Shutting down server...")

	// The context is used to inform the server it has 10 seconds to finish
	// the request it is currently handling
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := server.Shutdown(ctx); err != nil {
		logger.Error("Server forced to shutdown: ", err)
	}

	logger.Info("Server exited")
}
