package middleware

import (
	"log"
	"time"

	"github.com/gin-gonic/gin"
)

// LoggerMiddleware provides request/response logging with enhanced information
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

		// Color code based on status
		var statusColor string
		switch {
		case statusCode >= 200 && statusCode < 300:
			statusColor = "\033[32m" // Green
		case statusCode >= 300 && statusCode < 400:
			statusColor = "\033[33m" // Yellow
		case statusCode >= 400 && statusCode < 500:
			statusColor = "\033[31m" // Red
		default:
			statusColor = "\033[35m" // Magenta
		}
		resetColor := "\033[0m"

		// Log request with enhanced information
		log.Printf("%s[%d]%s %s %s %s %v %s",
			statusColor,
			statusCode,
			resetColor,
			clientIP,
			method,
			path,
			latency,
			c.Request.UserAgent(),
		)

		// Log errors if any
		if len(c.Errors) > 0 {
			for _, err := range c.Errors {
				log.Printf("  Error: %v", err)
			}
		}

		// Log request body size if available
		if c.Request.ContentLength > 0 {
			log.Printf("  Request size: %d bytes", c.Request.ContentLength)
		}
	}
}

