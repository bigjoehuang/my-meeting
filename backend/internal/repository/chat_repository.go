package repository

import (
	"database/sql"
	"time"

	"meeting-app/internal/model"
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
	db      *sql.DB
	adapter *SQLAdapter
}

// recordingRepository implements RecordingRepository interface
type recordingRepository struct {
	db      *sql.DB
	adapter *SQLAdapter
}

// NewChatRepository creates a new instance of ChatRepository
func NewChatRepository(db *sql.DB) ChatRepository {
	return &chatRepository{
		db:      db,
		adapter: NewSQLAdapter(),
	}
}

// NewRecordingRepository creates a new instance of RecordingRepository
func NewRecordingRepository(db *sql.DB) RecordingRepository {
	return &recordingRepository{
		db:      db,
		adapter: NewSQLAdapter(),
	}
}

// CreateMessage inserts a new chat message into the database
func (r *chatRepository) CreateMessage(message *model.ChatMessage) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		query := `
			INSERT INTO chat_messages (meeting_id, sender_user_id, message_type, content, sent_at)
			VALUES (?, ?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, message.MeetingID, message.SenderUserID, message.MessageType, message.Content, now)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		message.ID = id
		message.SentAt = now
		return nil
	} else {
		query := `
			INSERT INTO chat_messages (meeting_id, sender_user_id, message_type, content, sent_at)
			VALUES ($1, $2, $3, $4, $5)
			RETURNING id, sent_at`
		
		err := r.db.QueryRow(query, message.MeetingID, message.SenderUserID, message.MessageType, message.Content, now).
			Scan(&message.ID, &message.SentAt)
		
		if err != nil {
			return err
		}
		
		message.SentAt = now
		return nil
	}
}

// GetMessages retrieves chat messages for a meeting
func (r *chatRepository) GetMessages(meetingID int64, limit int, beforeID int64) ([]*model.ChatMessage, error) {
	var query string
	var args []interface{}

	if beforeID > 0 {
		query = r.adapter.ConvertPlaceholders(`
			SELECT id, meeting_id, sender_user_id, message_type, content, sent_at, is_deleted
			FROM chat_messages
			WHERE meeting_id = $1 AND id < $2 AND is_deleted = false
			ORDER BY sent_at DESC
			LIMIT $3`)
		args = []interface{}{meetingID, beforeID, limit}
	} else {
		query = r.adapter.ConvertPlaceholders(`
			SELECT id, meeting_id, sender_user_id, message_type, content, sent_at, is_deleted
			FROM chat_messages
			WHERE meeting_id = $1 AND is_deleted = false
			ORDER BY sent_at DESC
			LIMIT $2`)
		args = []interface{}{meetingID, limit}
	}

	rows, err := r.db.Query(query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var messages []*model.ChatMessage
	for rows.Next() {
		message := &model.ChatMessage{}
		err := rows.Scan(&message.ID, &message.MeetingID, &message.SenderUserID,
			&message.MessageType, &message.Content, &message.SentAt, &message.IsDeleted)
		if err != nil {
			return nil, err
		}
		messages = append(messages, message)
	}

	// Reverse the slice to get chronological order
	for i, j := 0, len(messages)-1; i < j; i, j = i+1, j-1 {
		messages[i], messages[j] = messages[j], messages[i]
	}

	if err = rows.Err(); err != nil {
		return nil, err
	}

	return messages, nil
}

// DeleteMessage marks a chat message as deleted
func (r *chatRepository) DeleteMessage(id int64) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE chat_messages SET is_deleted = true WHERE id = $1`)

	result, err := r.db.Exec(query, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// CreateRecording inserts a new recording into the database
func (r *recordingRepository) CreateRecording(recording *model.Recording) error {
	now := time.Now()
	
	if r.adapter.IsMySQL() {
		query := `
			INSERT INTO recordings (meeting_id, file_url, file_size, duration, created_at, created_by)
			VALUES (?, ?, ?, ?, ?, ?)`
		
		result, err := r.db.Exec(query, recording.MeetingID, recording.FileURL, recording.FileSize,
			recording.Duration, now, recording.CreatedBy)
		if err != nil {
			return err
		}
		
		id, err := result.LastInsertId()
		if err != nil {
			return err
		}
		recording.ID = id
		recording.CreatedAt = now
		return nil
	} else {
		query := `
			INSERT INTO recordings (meeting_id, file_url, file_size, duration, created_at, created_by)
			VALUES ($1, $2, $3, $4, $5, $6)
			RETURNING id, created_at`
		
		err := r.db.QueryRow(query, recording.MeetingID, recording.FileURL, recording.FileSize,
			recording.Duration, now, recording.CreatedBy).
			Scan(&recording.ID, &recording.CreatedAt)
		
		if err != nil {
			return err
		}
		
		recording.CreatedAt = now
		return nil
	}
}

// GetRecordings retrieves all recordings for a meeting
func (r *recordingRepository) GetRecordings(meetingID int64) ([]*model.Recording, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, file_url, file_size, duration, created_at, created_by, is_available
		FROM recordings
		WHERE meeting_id = $1 AND is_available = true
		ORDER BY created_at DESC`)

	rows, err := r.db.Query(query, meetingID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var recordings []*model.Recording
	for rows.Next() {
		recording := &model.Recording{}
		err := rows.Scan(&recording.ID, &recording.MeetingID, &recording.FileURL,
			&recording.FileSize, &recording.Duration, &recording.CreatedAt, &recording.CreatedBy, &recording.IsAvailable)
		if err != nil {
			return nil, err
		}
		recordings = append(recordings, recording)
	}

	if err = rows.Err(); err != nil {
		return nil, err
	}

	return recordings, nil
}

// GetRecordingByID retrieves a recording by ID
func (r *recordingRepository) GetRecordingByID(id int64) (*model.Recording, error) {
	query := r.adapter.ConvertPlaceholders(`
		SELECT id, meeting_id, file_url, file_size, duration, created_at, created_by, is_available
		FROM recordings
		WHERE id = $1`)

	recording := &model.Recording{}
	err := r.db.QueryRow(query, id).
		Scan(&recording.ID, &recording.MeetingID, &recording.FileURL,
			&recording.FileSize, &recording.Duration, &recording.CreatedAt, &recording.CreatedBy, &recording.IsAvailable)

	if err != nil {
		if err == sql.ErrNoRows {
			return nil, nil
		}
		return nil, err
	}

	return recording, nil
}

// UpdateRecording updates a recording's information
func (r *recordingRepository) UpdateRecording(recording *model.Recording) error {
	query := r.adapter.ConvertPlaceholders(`UPDATE recordings SET file_url = $1, file_size = $2, duration = $3, is_available = $4 WHERE id = $5`)

	result, err := r.db.Exec(query, recording.FileURL, recording.FileSize, recording.Duration, recording.IsAvailable, recording.ID)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}

// DeleteRecording removes a recording from the database
func (r *recordingRepository) DeleteRecording(id int64) error {
	query := r.adapter.ConvertPlaceholders(`DELETE FROM recordings WHERE id = $1`)

	result, err := r.db.Exec(query, id)
	if err != nil {
		return err
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return err
	}

	if rowsAffected == 0 {
		return sql.ErrNoRows
	}

	return nil
}
