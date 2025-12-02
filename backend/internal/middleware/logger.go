package middleware

import (
	"time"

	"github.com/gin-gonic/gin"
	"meeting-app/internal/logger"
)

// LoggerMiddleware provides request/response logging with enhanced information using structured logging
func LoggerMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		// Start timer
		start := time.Now()
		path := c.Request.URL.Path
		raw := c.Request.URL.RawQuery
		method := c.Request.Method
		clientIP := c.ClientIP()

		// Process request
		c.Next()

		// Calculate request duration
		latency := time.Since(start)
		statusCode := c.Writer.Status()

		// Build log message
		if raw != "" {
			path = path + "?" + raw
		}

		// Create structured log entry
		entry := logger.WithFields(map[string]interface{}{
			"status_code": statusCode,
			"method":      method,
			"path":        path,
			"ip":          clientIP,
			"latency":     latency.String(),
			"latency_ms":  latency.Milliseconds(),
			"user_agent":  c.Request.UserAgent(),
		})

		// Add request size if available
		if c.Request.ContentLength > 0 {
			entry = entry.WithField("request_size", c.Request.ContentLength)
		}

		// Add user ID if authenticated
		if userID := c.GetInt64("user_id"); userID > 0 {
			entry = entry.WithField("user_id", userID)
		}

		// Log based on status code
		switch {
		case statusCode >= 500:
			entry.Error("HTTP Request")
		case statusCode >= 400:
			entry.Warn("HTTP Request")
		default:
			entry.Info("HTTP Request")
		}

		// Log errors if any
		if len(c.Errors) > 0 {
			for _, err := range c.Errors {
				logger.WithError(err).WithFields(map[string]interface{}{
					"path": path,
					"ip":   clientIP,
				}).Error("Request error")
			}
		}
	}
}

