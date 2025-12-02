package service

import (
	"fmt"
	"path/filepath"

	"meeting-app/internal/config"
	"meeting-app/internal/model"
	"meeting-app/internal/recording"
	"meeting-app/internal/repository"
	"meeting-app/internal/sfu"
)

// ChatService defines the interface for chat business logic
type ChatService interface {
	SendMessage(meetingID int64, senderUserID int64, messageType string, content string) (*model.ChatMessage, error)
	GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error)
	DeleteMessage(messageID int64) error
}

// RecordingService defines the interface for recording business logic
type RecordingService interface {
	StartRecording(meetingID int64, userID int64) error
	StopRecording(meetingID int64, userID int64) (*model.Recording, error)
	GetRecordingStatus(meetingID int64) (bool, error)
	CreateRecording(meetingID int64, fileURL string, fileSize int64, duration int, createdBy int64) (*model.Recording, error)
	GetRecordings(meetingID int64) ([]*model.Recording, error)
	GetRecordingByID(id int64) (*model.Recording, error)
	UpdateRecording(id int64, fileURL string, fileSize int64, duration int) (*model.Recording, error)
	DeleteRecording(id int64) error
}

// chatService implements ChatService interface
type chatService struct {
	chatRepo    repository.ChatRepository
	meetingRepo repository.MeetingRepository
	userRepo    repository.UserRepository
}

// recordingService implements RecordingService interface
type recordingService struct {
	recordingRepo repository.RecordingRepository
	meetingRepo   repository.MeetingRepository
	userRepo      repository.UserRepository
	recordingMgr  *recording.Manager
	sfu           *sfu.SFU
}

// NewChatService creates a new instance of ChatService
func NewChatService(chatRepo repository.ChatRepository, meetingRepo repository.MeetingRepository, userRepo repository.UserRepository) ChatService {
	return &chatService{
		chatRepo:    chatRepo,
		meetingRepo: meetingRepo,
		userRepo:    userRepo,
	}
}

// NewRecordingService creates a new instance of RecordingService
func NewRecordingService(recordingRepo repository.RecordingRepository, meetingRepo repository.MeetingRepository, userRepo repository.UserRepository, sfuInstance *sfu.SFU) RecordingService {
	cfg := config.GetConfig()
	storagePath := cfg.Recording.StoragePath
	if storagePath == "" {
		storagePath = "./recordings"
	}
	// Convert to absolute path
	absPath, err := filepath.Abs(storagePath)
	if err != nil {
		absPath = storagePath
	}
	
	return &recordingService{
		recordingRepo: recordingRepo,
		meetingRepo:   meetingRepo,
		userRepo:      userRepo,
		recordingMgr:  recording.NewManager(absPath),
		sfu:           sfuInstance,
	}
}

// SendMessage sends a new chat message in a meeting
func (s *chatService) SendMessage(meetingID int64, senderUserID int64, messageType string, content string) (*model.ChatMessage, error) {
	if meetingID <= 0 {
		return nil, fmt.Errorf("invalid meeting id")
	}

	if senderUserID <= 0 {
		return nil, fmt.Errorf("invalid sender user id")
	}

	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
	}

	if !meeting.IsActive {
		return nil, ErrMeetingNotActive
	}

	_, err = s.userRepo.GetByID(senderUserID)
	if err != nil {
		return nil, err
	}

	if content == "" {
		return nil, fmt.Errorf("message content cannot be empty")
	}

	message := &model.ChatMessage{
		MeetingID:    meetingID,
		SenderUserID: senderUserID,
		MessageType:  messageType,
		Content:      content,
		IsDeleted:    false,
	}

	if err := s.chatRepo.CreateMessage(message); err != nil {
		return nil, fmt.Errorf("failed to send message: %w", err)
	}

	return message, nil
}

// GetMessages retrieves chat messages from a meeting
func (s *chatService) GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error) {
	if meetingID <= 0 {
		return nil, fmt.Errorf("invalid meeting id")
	}

	if limit <= 0 || limit > 100 {
		limit = 50
	}

	_, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	messages, err := s.chatRepo.GetMessages(meetingID, limit, beforeID)
	if err != nil {
		return nil, err
	}

	return messages, nil
}

// DeleteMessage marks a message as deleted
func (s *chatService) DeleteMessage(messageID int64) error {
	if messageID <= 0 {
		return fmt.Errorf("invalid message id")
	}

	return s.chatRepo.DeleteMessage(messageID)
}

// CreateRecording creates a new meeting recording
func (s *recordingService) CreateRecording(meetingID int64, fileURL string, fileSize int64, duration int, createdBy int64) (*model.Recording, error) {
	if meetingID <= 0 {
		return nil, fmt.Errorf("invalid meeting id")
	}

	if fileURL == "" {
		return nil, fmt.Errorf("file url cannot be empty")
	}

	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
	}

	_, err = s.userRepo.GetByID(createdBy)
	if err != nil {
		return nil, err
	}

	recording := &model.Recording{
		MeetingID:   meeting.ID,
		FileURL:     fileURL,
		FileSize:    fileSize,
		Duration:    duration,
		CreatedBy:   createdBy,
		IsAvailable: true,
	}

	if err := s.recordingRepo.CreateRecording(recording); err != nil {
		return nil, fmt.Errorf("failed to create recording: %w", err)
	}

	return recording, nil
}

// GetRecordings retrieves all recordings for a meeting
func (s *recordingService) GetRecordings(meetingID int64) ([]*model.Recording, error) {
	if meetingID <= 0 {
		return nil, fmt.Errorf("invalid meeting id")
	}

	_, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}

	recordings, err := s.recordingRepo.GetRecordings(meetingID)
	if err != nil {
		return nil, err
	}

	return recordings, nil
}

// GetRecordingByID retrieves a recording by ID
func (s *recordingService) GetRecordingByID(id int64) (*model.Recording, error) {
	if id <= 0 {
		return nil, fmt.Errorf("invalid recording id")
	}

	recording, err := s.recordingRepo.GetRecordingByID(id)
	if err != nil {
		return nil, err
	}
	if recording == nil {
		return nil, fmt.Errorf("recording not found")
	}

	return recording, nil
}

// UpdateRecording updates recording information
func (s *recordingService) UpdateRecording(id int64, fileURL string, fileSize int64, duration int) (*model.Recording, error) {
	recording, err := s.GetRecordingByID(id)
	if err != nil {
		return nil, err
	}

	if fileURL != "" {
		recording.FileURL = fileURL
	}
	if fileSize > 0 {
		recording.FileSize = fileSize
	}
	if duration > 0 {
		recording.Duration = duration
	}

	if err := s.recordingRepo.UpdateRecording(recording); err != nil {
		return nil, fmt.Errorf("failed to update recording: %w", err)
	}

	return recording, nil
}

// DeleteRecording deletes a recording
func (s *recordingService) DeleteRecording(id int64) error {
	recording, err := s.GetRecordingByID(id)
	if err != nil {
		return err
	}

	return s.recordingRepo.DeleteRecording(recording.ID)
}

// StartRecording starts recording for a meeting (host only)
func (s *recordingService) StartRecording(meetingID int64, userID int64) error {
	// Get meeting to verify user is host
	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return err
	}
	if meeting == nil {
		return ErrMeetingNotFound
	}

	// Check if user is the host
	if meeting.HostUserID != userID {
		return fmt.Errorf("only the host can start recording")
	}

	// Check if meeting is active
	if !meeting.IsActive {
		return ErrMeetingNotActive
	}

	// Check if already recording
	meetingUUID := meeting.MeetingID.String()
	if s.recordingMgr.IsRecording(meetingUUID) {
		return fmt.Errorf("recording is already in progress")
	}

	// Start recording
	recorder, err := s.recordingMgr.StartRecording(fmt.Sprintf("%d", meetingID), meetingUUID)
	if err != nil {
		return fmt.Errorf("failed to start recording: %w", err)
	}

	// Set recorder in SFU room
	room, ok := s.sfu.GetRoom(meetingUUID)
	if ok {
		room.SetRecorder(recorder)
	}

	return nil
}

// StopRecording stops recording for a meeting (host only)
func (s *recordingService) StopRecording(meetingID int64, userID int64) (*model.Recording, error) {
	// Get meeting to verify user is host
	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return nil, err
	}
	if meeting == nil {
		return nil, ErrMeetingNotFound
	}

	// Check if user is the host
	if meeting.HostUserID != userID {
		return nil, fmt.Errorf("only the host can stop recording")
	}

	// Stop recording
	meetingUUID := meeting.MeetingID.String()
	recorder, err := s.recordingMgr.StopRecording(meetingUUID)
	if err != nil {
		return nil, fmt.Errorf("failed to stop recording: %w", err)
	}

	// Clear recorder from SFU room
	room, ok := s.sfu.GetRoom(meetingUUID)
	if ok {
		room.SetRecorder(nil)
	}

	// Create recording record in database
	fileURL := recorder.GetFilepath()
	fileSize := recorder.GetFileSize()
	duration := recorder.GetDuration()

	recording := &model.Recording{
		MeetingID:   meeting.ID,
		FileURL:     fileURL,
		FileSize:    fileSize,
		Duration:    duration,
		CreatedBy:   userID,
		IsAvailable: true,
	}

	if err := s.recordingRepo.CreateRecording(recording); err != nil {
		return nil, fmt.Errorf("failed to save recording record: %w", err)
	}

	return recording, nil
}

// GetRecordingStatus returns whether a meeting is being recorded
func (s *recordingService) GetRecordingStatus(meetingID int64) (bool, error) {
	meeting, err := s.meetingRepo.GetMeetingByID(meetingID)
	if err != nil {
		return false, err
	}
	if meeting == nil {
		return false, ErrMeetingNotFound
	}

	meetingUUID := meeting.MeetingID.String()
	return s.recordingMgr.IsRecording(meetingUUID), nil
}
