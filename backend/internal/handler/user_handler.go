package handler

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"meeting-app/internal/middleware"
	"meeting-app/internal/service"
)

// UserHandler handles user-related HTTP requests
type UserHandler struct {
	userService service.UserService
}

// NewUserHandler creates a new UserHandler instance
func NewUserHandler(userService service.UserService) *UserHandler {
	return &UserHandler{
		userService: userService,
	}
}

// RegisterRequest represents user registration request
type RegisterRequest struct {
	Username string `json:"username" binding:"required,min=3,max=50"`
	Email    string `json:"email" binding:"required,email"`
	Password string `json:"password" binding:"required,min=6"`
	Nickname string `json:"nickname"`
	AvatarURL string `json:"avatar_url"` // 头像URL（系统头像emoji或上传的头像URL）
}

// LoginRequest represents user login request
type LoginRequest struct {
	Username string `json:"username" binding:"required"`
	Password string `json:"password" binding:"required"`
}

// UserResponse represents simple user response
type UserResponse struct {
	ID        int64  `json:"id"`
	Username  string `json:"username"`
	Email     string `json:"email"`
	Nickname  string `json:"nickname"`
	AvatarURL string `json:"avatar_url,omitempty"`
}

// Register handles user registration
func (h *UserHandler) Register(c *gin.Context) {
	var req RegisterRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	user, err := h.userService.RegisterUser(req.Username, req.Email, req.Password, req.Nickname, req.AvatarURL)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Registration failed", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusCreated, "User registered successfully", UserResponse{
		ID:        user.ID,
		Username:  user.Username,
		Email:     user.Email,
		Nickname:  user.Nickname,
		AvatarURL: user.AvatarURL,
	})
}

// Login handles user login
func (h *UserHandler) Login(c *gin.Context) {
	var req LoginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		middleware.ErrorResponseJSON(c, http.StatusBadRequest, "Invalid request parameters", err)
		return
	}

	user, err := h.userService.LoginUser(req.Username, req.Password)
	if err != nil {
		// 根据错误类型返回更友好的错误消息
		var errorMessage string
		if err == service.ErrUserNotFound {
			errorMessage = "用户名不存在"
		} else if err == service.ErrInvalidPassword {
			errorMessage = "密码错误"
		} else {
			errorMessage = "登录失败，请检查用户名和密码"
		}
		middleware.ErrorResponseJSON(c, http.StatusUnauthorized, errorMessage, err)
		return
	}

	// Generate JWT token
	token, err := middleware.GenerateToken(user.ID, user.Username)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusInternalServerError, "Failed to generate token", err)
		return
	}

	// Calculate expiration time (24 hours from now)
	expiresAt := time.Now().Add(24 * time.Hour)

	middleware.SuccessResponse(c, http.StatusOK, "Login successful", gin.H{
		"user_id":    user.ID,
		"username":   user.Username,
		"email":      user.Email,
		"nickname":   user.Nickname,
		"avatar_url": user.AvatarURL,
		"token":      token,
		"expires_at": expiresAt.Format(time.RFC3339),
	})
}

// GetUserProfile retrieves user profile by ID
func (h *UserHandler) GetUserProfile(c *gin.Context) {
	id, err := parseUserID(c)
	if err != nil {
		return
	}

	user, err := h.userService.GetUserByID(id)
	if err != nil {
		middleware.ErrorResponseJSON(c, http.StatusNotFound, "User not found", err)
		return
	}

	middleware.SuccessResponse(c, http.StatusOK, "success", UserResponse{
		ID:        user.ID,
		Username:  user.Username,
		Email:     user.Email,
		Nickname:  user.Nickname,
		AvatarURL: user.AvatarURL,
	})
}
