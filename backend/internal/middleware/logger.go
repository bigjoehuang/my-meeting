package middleware

import (
	"bytes"
	"io"
	"time"

	"meeting-app/internal/logger"

	"github.com/gin-gonic/gin"
)

const (
	// maxBodySize 限制记录的最大请求/响应体大小（10KB）
	maxBodySize = 10 * 1024
)

// sensitiveFields 需要脱敏的字段列表
var sensitiveFields = []string{
	"password",
	"old_password",
	"new_password",
	"token",
	"access_token",
	"refresh_token",
	"authorization",
}

// responseWriter 是一个包装器，用于捕获响应体
type responseWriter struct {
	gin.ResponseWriter
	body *bytes.Buffer
}

func (w *responseWriter) Write(b []byte) (int, error) {
	// 写入到缓冲区（用于日志）
	w.body.Write(b)
	// 写入到原始响应
	return w.ResponseWriter.Write(b)
}

// LoggerMiddleware provides request/response logging with enhanced information using structured logging
// It logs request body, response body, and other request/response details
func LoggerMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		// Start timer
		start := time.Now()
		path := c.Request.URL.Path
		raw := c.Request.URL.RawQuery
		method := c.Request.Method
		clientIP := c.ClientIP()

		// 读取请求体
		var requestBody string
		if c.Request.Body != nil {
			bodyBytes, err := io.ReadAll(c.Request.Body)
			if err == nil {
				// 限制请求体大小
				if len(bodyBytes) > maxBodySize {
					requestBody = string(bodyBytes[:maxBodySize]) + "... (truncated)"
				} else {
					requestBody = string(bodyBytes)
				}
				// 重新设置请求体，以便后续处理
				c.Request.Body = io.NopCloser(bytes.NewBuffer(bodyBytes))
			}
		}

		// 创建响应体捕获器
		responseBody := &bytes.Buffer{}
		writer := &responseWriter{
			ResponseWriter: c.Writer,
			body:           responseBody,
		}
		c.Writer = writer

		// Process request
		c.Next()

		// Calculate request duration
		latency := time.Since(start)
		statusCode := c.Writer.Status()

		// 获取响应体
		var responseBodyStr string
		if responseBody.Len() > 0 {
			bodyBytes := responseBody.Bytes()
			// 限制响应体大小
			if len(bodyBytes) > maxBodySize {
				responseBodyStr = string(bodyBytes[:maxBodySize]) + "... (truncated)"
			} else {
				responseBodyStr = string(bodyBytes)
			}
		}

		// Build log message
		if raw != "" {
			path = path + "?" + raw
		}

		// Create structured log entry
		fields := map[string]interface{}{
			"component":   "gin",
			"status_code": statusCode,
			"method":      method,
			"path":        path,
			"ip":          clientIP,
			"latency":     latency.String(),
			"latency_ms":  latency.Milliseconds(),
			"user_agent":  c.Request.UserAgent(),
		}

		// 添加请求体
		if requestBody != "" {
			fields["request_body"] = requestBody
		}

		// 添加响应体
		if responseBodyStr != "" {
			fields["response_body"] = responseBodyStr
		}

		// Add request size if available
		if c.Request.ContentLength > 0 {
			fields["request_size"] = c.Request.ContentLength
		}

		// Add user ID if authenticated
		if userID := c.GetInt64("user_id"); userID > 0 {
			fields["user_id"] = userID
		}

		entry := logger.WithFields(fields)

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
					"component": "gin",
					"path":      path,
					"ip":        clientIP,
				}).Error("Request error")
			}
		}
	}
}
