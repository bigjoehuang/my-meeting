package middleware

import (
	"github.com/gin-gonic/gin"
	"meeting-app/internal/errors"
)

// ErrorHandlerMiddleware provides unified error handling
func ErrorHandlerMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Next()

		// Handle errors if any (only if not already handled)
		if len(c.Errors) > 0 && !c.Writer.Written() {
			err := c.Errors.Last()
			
			// Map error to AppError
			appErr := errors.MapServiceError(err.Err)
			if appErr == nil {
				// Fallback for unmapped errors
				appErr = errors.NewAppErrorWithError(
					errors.ErrCodeInternalServer,
					"Request failed",
					err.Err,
				)
			}

			// Send error response
			c.JSON(appErr.HTTPStatus, appErr.ToResponse())
			return
		}
	}
}

// ErrorResponse creates a standardized error response using error codes
func ErrorResponse(c *gin.Context, err error) {
	appErr := errors.MapServiceErrorToAppError(err)
	if appErr == nil {
		appErr = errors.NewAppError(errors.ErrCodeInternalServer, "Internal server error")
	}
	c.JSON(appErr.HTTPStatus, appErr.ToResponse())
}

// ErrorResponseWithCode creates a standardized error response with specific error code
func ErrorResponseWithCode(c *gin.Context, code errors.ErrorCode, message string) {
	appErr := errors.NewAppError(code, message)
	c.JSON(appErr.HTTPStatus, appErr.ToResponse())
}

// ErrorResponseWithDetails creates a standardized error response with details
func ErrorResponseWithDetails(c *gin.Context, code errors.ErrorCode, message, details string) {
	appErr := errors.NewAppErrorWithDetails(code, message, details)
	c.JSON(appErr.HTTPStatus, appErr.ToResponse())
}

// SuccessResponse creates a standardized success response
func SuccessResponse(c *gin.Context, statusCode int, message string, data interface{}) {
	response := errors.NewSuccessResponse(message, data)
	c.JSON(statusCode, response)
}

