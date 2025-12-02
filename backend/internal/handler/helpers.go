package handler

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"

	"meeting-app/internal/middleware"
	"meeting-app/internal/model"
)

// getUserID extracts and validates user ID from context
// Returns 0 if user is not authenticated
func getUserID(c *gin.Context) int64 {
	return c.GetInt64("user_id")
}

// requireAuth checks if user is authenticated
// Returns false and sends error response if not authenticated
func requireAuth(c *gin.Context) bool {
	userID := getUserID(c)
	if userID == 0 {
		middleware.ErrorResponseJSON(c, http.StatusUnauthorized, "User not authenticated", nil)
		return false
	}
	return true
}

// parseIDParam parses ID parameter from URL path
func parseIDParam(c *gin.Context, paramName string) (int64, error) {
	idStr := c.Param(paramName)
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid ID parameter", err)
		return 0, err
	}
	return id, nil
}

// parseMeetingID parses meeting ID from URL path
func parseMeetingID(c *gin.Context) (int64, error) {
	return parseIDParam(c, "id")
}

// parseUserID parses user ID from URL path
func parseUserID(c *gin.Context) (int64, error) {
	return parseIDParam(c, "id")
}

// getUserDisplayName returns the display name for a user (nickname or username)
func getUserDisplayName(user *model.User) string {
	if user.Nickname != "" {
		return user.Nickname
	}
	return user.Username
}
