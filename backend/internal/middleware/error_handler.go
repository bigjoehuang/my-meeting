package middleware

import (
	"net/http"

	"github.com/gin-gonic/gin"
)

// ErrorResponse represents a standardized error response
type ErrorResponse struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
	Error   string `json:"error,omitempty"`
}

// SuccessResponseData represents a standardized success response
type SuccessResponseData struct {
	Code    int         `json:"code"`
	Message string      `json:"message"`
	Data    interface{} `json:"data,omitempty"`
}

// ErrorHandlerMiddleware provides unified error handling
func ErrorHandlerMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Next()

		// Handle errors if any (only if not already handled)
		if len(c.Errors) > 0 && !c.Writer.Written() {
			err := c.Errors.Last()
			
			// Determine status code
			statusCode := http.StatusInternalServerError
			if err.Type == gin.ErrorTypeBind {
				statusCode = http.StatusBadRequest
			} else if err.Type == gin.ErrorTypePublic {
				statusCode = http.StatusBadRequest
			}

			// Send error response
			c.JSON(statusCode, ErrorResponse{
				Code:    statusCode,
				Message: "Request failed",
				Error:   err.Error(),
			})
			return
		}
	}
}

// ErrorResponseJSON creates a standardized error response
func ErrorResponseJSON(c *gin.Context, statusCode int, message string, err error) {
	response := ErrorResponse{
		Code:    statusCode,
		Message: message,
	}
	if err != nil {
		response.Error = err.Error()
	}
	c.JSON(statusCode, response)
}

// SuccessResponse creates a standardized success response
func SuccessResponse(c *gin.Context, statusCode int, message string, data interface{}) {
	// Always use 200 as code in response body (HTTP status code is separate)
	response := SuccessResponseData{
		Code:    200,
		Message: message,
		Data:    data,
	}
	c.JSON(statusCode, response)
}

