package recording

import (
	"fmt"
	"sync"

	"github.com/pion/webrtc/v3"
	"meeting-app/internal/logger"
)

// Manager manages all active recordings
type Manager struct {
	recordings map[string]*Recorder // key: meetingUUID
	mu         sync.RWMutex
	storagePath string
}

// NewManager creates a new recording manager
func NewManager(storagePath string) *Manager {
	return &Manager{
		recordings:  make(map[string]*Recorder),
		storagePath: storagePath,
	}
}

// StartRecording starts recording for a meeting
func (m *Manager) StartRecording(meetingID, meetingUUID string) (*Recorder, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	// Check if recording already exists
	if rec, exists := m.recordings[meetingUUID]; exists && rec.IsActive() {
		return rec, nil
	}

	// Create new recorder
	recorder, err := NewRecorder(meetingID, meetingUUID, m.storagePath)
	if err != nil {
		return nil, fmt.Errorf("failed to create recorder: %w", err)
	}

	m.recordings[meetingUUID] = recorder

	logger.WithFields(map[string]interface{}{
		"meeting_id":   meetingID,
		"meeting_uuid": meetingUUID,
		"filepath":     recorder.Filepath,
	}).Info("Recording started")

	return recorder, nil
}

// StopRecording stops recording for a meeting
func (m *Manager) StopRecording(meetingUUID string) (*Recorder, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	recorder, exists := m.recordings[meetingUUID]
	if !exists {
		return nil, fmt.Errorf("recording not found for meeting %s", meetingUUID)
	}

	if !recorder.IsActive() {
		return recorder, nil
	}

	// Stop the recorder
	if err := recorder.Stop(); err != nil {
		return nil, fmt.Errorf("failed to stop recorder: %w", err)
	}

	// Remove from active recordings
	delete(m.recordings, meetingUUID)

	logger.WithFields(map[string]interface{}{
		"meeting_uuid": meetingUUID,
		"filepath":     recorder.Filepath,
		"duration":     recorder.GetDuration(),
	}).Info("Recording stopped")

	return recorder, nil
}

// GetRecording returns the active recorder for a meeting
func (m *Manager) GetRecording(meetingUUID string) (*Recorder, bool) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	recorder, exists := m.recordings[meetingUUID]
	if !exists || !recorder.IsActive() {
		return nil, false
	}

	return recorder, true
}

// IsRecording returns whether a meeting is being recorded
func (m *Manager) IsRecording(meetingUUID string) bool {
	m.mu.RLock()
	defer m.mu.RUnlock()

	recorder, exists := m.recordings[meetingUUID]
	return exists && recorder.IsActive()
}

// AddTrack adds a track to be recorded for a meeting
func (m *Manager) AddTrack(meetingUUID string, peerID string, userID int64, track interface{}) error {
	m.mu.RLock()
	recorder, exists := m.recordings[meetingUUID]
	m.mu.RUnlock()

	if !exists || !recorder.IsActive() {
		return fmt.Errorf("recording not active for meeting %s", meetingUUID)
	}

	// Type assertion for webrtc.TrackRemote
	trackRemote, ok := track.(*webrtc.TrackRemote)
	if !ok {
		return fmt.Errorf("invalid track type")
	}

	recorder.AddTrack(peerID, userID, trackRemote)
	return nil
}

