package repository

import (
	"errors"

	"meeting-app/internal/model"
	"gorm.io/gorm"
)

// ChatRepository defines the interface for chat data operations
type ChatRepository interface {
	CreateMessage(message *model.ChatMessage) error
	GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error)
	DeleteMessage(id int64) error
}

// RecordingRepository defines the interface for recording data operations
type RecordingRepository interface {
	CreateRecording(recording *model.Recording) error
	GetRecordings(meetingID int64) ([]*model.Recording, error)
	GetRecordingByID(id int64) (*model.Recording, error)
	UpdateRecording(recording *model.Recording) error
	DeleteRecording(id int64) error
}

// chatRepository implements ChatRepository interface
type chatRepository struct {
	db *gorm.DB
}

// recordingRepository implements RecordingRepository interface
type recordingRepository struct {
	db *gorm.DB
}

// NewChatRepository creates a new instance of ChatRepository
func NewChatRepository(db *gorm.DB) ChatRepository {
	return &chatRepository{
		db: db,
	}
}

// NewRecordingRepository creates a new instance of RecordingRepository
func NewRecordingRepository(db *gorm.DB) RecordingRepository {
	return &recordingRepository{
		db: db,
	}
}

// CreateMessage inserts a new chat message into the database
func (r *chatRepository) CreateMessage(message *model.ChatMessage) error {
	return r.db.Create(message).Error
}

// GetMessages retrieves chat messages for a meeting
func (r *chatRepository) GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error) {
	var messages []*model.ChatMessage
	query := r.db.Where("meeting_id = ? AND is_deleted = ?", meetingID, false)
	
	if beforeID > 0 {
		query = query.Where("id < ?", beforeID)
	}
	
	err := query.Order("sent_at DESC").Limit(limit).Find(&messages).Error
	if err != nil {
		return nil, err
	}
	
	// Reverse the slice to get chronological order
	for i, j := 0, len(messages)-1; i < j; i, j = i+1, j-1 {
		messages[i], messages[j] = messages[j], messages[i]
	}
	
	return messages, nil
}

// DeleteMessage marks a chat message as deleted
func (r *chatRepository) DeleteMessage(id int64) error {
	result := r.db.Model(&model.ChatMessage{}).Where("id = ?", id).Update("is_deleted", true)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// CreateRecording inserts a new recording into the database
func (r *recordingRepository) CreateRecording(recording *model.Recording) error {
	return r.db.Create(recording).Error
}

// GetRecordings retrieves all recordings for a meeting
func (r *recordingRepository) GetRecordings(meetingID int64) ([]*model.Recording, error) {
	var recordings []*model.Recording
	err := r.db.Where("meeting_id = ? AND is_available = ?", meetingID, true).
		Order("created_at DESC").
		Find(&recordings).Error
	if err != nil {
		return nil, err
	}
	return recordings, nil
}

// GetRecordingByID retrieves a recording by ID
func (r *recordingRepository) GetRecordingByID(id int64) (*model.Recording, error) {
	var recording model.Recording
	err := r.db.First(&recording, id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &recording, nil
}

// UpdateRecording updates a recording's information
func (r *recordingRepository) UpdateRecording(recording *model.Recording) error {
	result := r.db.Model(recording).Updates(map[string]interface{}{
		"file_url":     recording.FileURL,
		"file_size":    recording.FileSize,
		"duration":     recording.Duration,
		"is_available": recording.IsAvailable,
	})
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

// DeleteRecording removes a recording from the database
func (r *recordingRepository) DeleteRecording(id int64) error {
	result := r.db.Delete(&model.Recording{}, id)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}
