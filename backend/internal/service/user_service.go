package service

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"regexp"

	"meeting-app/internal/model"
	"meeting-app/internal/repository"
)

// UserService defines the interface for user business logic
type UserService interface {
	RegisterUser(username, email, password, nickname, avatarURL string) (*model.User, error)
	LoginUser(username, password string) (*model.User, error)
	GetUserByID(id int64) (*model.User, error)
	GetUserByUsername(username string) (*model.User, error)
	UpdateUserProfile(id int64, nickname, avatarURL string) (*model.User, error)
	DeleteUser(id int64) error
	UpdateLastLogin(id int64) error
}

// userService implements UserService interface
type userService struct {
	userRepo repository.UserRepository
}

// NewUserService creates a new instance of UserService
func NewUserService(userRepo repository.UserRepository) UserService {
	return &userService{
		userRepo: userRepo,
	}
}

// RegisterUser creates a new user account
func (s *userService) RegisterUser(username, email, password, nickname, avatarURL string) (*model.User, error) {
	if err := validateUsername(username); err != nil {
		return nil, err
	}
	if err := validateEmail(email); err != nil {
		return nil, err
	}
	if err := validatePassword(password); err != nil {
		return nil, err
	}

	existingUser, err := s.userRepo.GetByUsername(username)
	if err != nil {
		return nil, err
	}
	if existingUser != nil {
		return nil, ErrUserAlreadyExists
	}

	existingUser, err = s.userRepo.GetByEmail(email)
	if err != nil {
		return nil, err
	}
	if existingUser != nil {
		return nil, ErrUserAlreadyExists
	}

	passwordHash := hashPassword(password)

	user := &model.User{
		Username:     username,
		Email:        email,
		PasswordHash: passwordHash,
		Nickname:     nickname,
		AvatarURL:    avatarURL,
		IsActive:     true,
	}

	if err := s.userRepo.Create(user); err != nil {
		return nil, fmt.Errorf("failed to create user: %w", err)
	}

	return user, nil
}

// LoginUser authenticates a user with username and password
func (s *userService) LoginUser(username, password string) (*model.User, error) {
	user, err := s.userRepo.GetByUsername(username)
	if err != nil {
		return nil, err
	}
	if user == nil {
		return nil, ErrUserNotFound
	}

	passwordHash := hashPassword(password)
	if user.PasswordHash != passwordHash {
		return nil, ErrInvalidPassword
	}

	if err := s.userRepo.UpdateLastLogin(user.ID); err != nil {
		// Log error but don't fail login
		// Last login update is not critical for authentication
	}

	return user, nil
}

// GetUserByID retrieves a user by ID
func (s *userService) GetUserByID(id int64) (*model.User, error) {
	if id <= 0 {
		return nil, fmt.Errorf("invalid user id")
	}

	user, err := s.userRepo.GetByID(id)
	if err != nil {
		return nil, err
	}
	if user == nil {
		return nil, ErrUserNotFound
	}

	return user, nil
}

// GetUserByUsername retrieves a user by username
func (s *userService) GetUserByUsername(username string) (*model.User, error) {
	if username == "" {
		return nil, fmt.Errorf("username cannot be empty")
	}

	user, err := s.userRepo.GetByUsername(username)
	if err != nil {
		return nil, err
	}
	if user == nil {
		return nil, ErrUserNotFound
	}

	return user, nil
}

// UpdateUserProfile updates user's nickname and avatar
func (s *userService) UpdateUserProfile(id int64, nickname, avatarURL string) (*model.User, error) {
	user, err := s.GetUserByID(id)
	if err != nil {
		return nil, err
	}

	user.Nickname = nickname
	user.AvatarURL = avatarURL

	if err := s.userRepo.Update(user); err != nil {
		return nil, fmt.Errorf("failed to update user: %w", err)
	}

	return user, nil
}

// DeleteUser deletes a user account
func (s *userService) DeleteUser(id int64) error {
	user, err := s.GetUserByID(id)
	if err != nil {
		return err
	}

	return s.userRepo.Delete(user.ID)
}

// UpdateLastLogin updates the last login time for a user
func (s *userService) UpdateLastLogin(id int64) error {
	_, err := s.GetUserByID(id)
	if err != nil {
		return err
	}

	return s.userRepo.UpdateLastLogin(id)
}

// validateUsername validates username format
func validateUsername(username string) error {
	if len(username) < 3 || len(username) > 50 {
		return ErrInvalidUsername
	}

	matched, err := regexp.MatchString(`^[a-zA-Z0-9_]+$`, username)
	if err != nil || !matched {
		return ErrInvalidUsername
	}

	return nil
}

// validateEmail validates email format
func validateEmail(email string) error {
	if len(email) == 0 || len(email) > 100 {
		return ErrInvalidEmail
	}

	matched, err := regexp.MatchString(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`, email)
	if err != nil || !matched {
		return ErrInvalidEmail
	}

	return nil
}

// validatePassword validates password strength
func validatePassword(password string) error {
	if len(password) < 6 {
		return ErrWeakPassword
	}

	return nil
}

// hashPassword creates a SHA256 hash of the password
func hashPassword(password string) string {
	hash := sha256.Sum256([]byte(password))
	return hex.EncodeToString(hash[:])
}
