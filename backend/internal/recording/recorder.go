package recording

import (
	"bufio"
	"fmt"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/pion/webrtc/v3"
	"meeting-app/internal/logger"
)

// Recorder manages recording for a meeting
type Recorder struct {
	MeetingID    string
	MeetingUUID  string
	Filepath     string
	File         *os.File
	Writer       *bufio.Writer
	StartTime    time.Time
	IsRecording  bool
	mu           sync.RWMutex
	tracks       map[string]*TrackRecorder // key: peerID_userID_trackID
}

// TrackRecorder records a single track
type TrackRecorder struct {
	PeerID    string
	UserID    int64
	TrackID   string
	TrackKind string
	StartTime time.Time
}

// NewRecorder creates a new recorder for a meeting
func NewRecorder(meetingID, meetingUUID string, storagePath string) (*Recorder, error) {
	// Create storage directory if it doesn't exist
	if err := os.MkdirAll(storagePath, 0755); err != nil {
		return nil, fmt.Errorf("failed to create storage directory: %w", err)
	}

	// Generate filename with timestamp
	timestamp := time.Now().Format("20060102_150405")
	filename := fmt.Sprintf("meeting_%s_%s.raw", meetingUUID, timestamp)
	filepath := filepath.Join(storagePath, filename)

	file, err := os.Create(filepath)
	if err != nil {
		return nil, fmt.Errorf("failed to create recording file: %w", err)
	}

	return &Recorder{
		MeetingID:   meetingID,
		MeetingUUID: meetingUUID,
		Filepath:   filepath,
		File:       file,
		Writer:     bufio.NewWriter(file),
		StartTime:  time.Now(),
		IsRecording: true,
		tracks:     make(map[string]*TrackRecorder),
	}, nil
}

// AddTrack adds a track to be recorded
func (r *Recorder) AddTrack(peerID string, userID int64, track *webrtc.TrackRemote) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if !r.IsRecording {
		return
	}

	trackKey := fmt.Sprintf("%s_%d_%s", peerID, userID, track.ID())
	
	// Check if track is already being recorded
	if _, exists := r.tracks[trackKey]; exists {
		return
	}

	trackRecorder := &TrackRecorder{
		PeerID:    peerID,
		UserID:    userID,
		TrackID:   track.ID(),
		TrackKind: track.Kind().String(),
		StartTime: time.Now(),
	}
	r.tracks[trackKey] = trackRecorder

	// Start recording this track in a goroutine
	go r.recordTrack(trackKey, track)
	
	logger.WithFields(map[string]interface{}{
		"meeting_id": r.MeetingUUID,
		"peer_id":    peerID,
		"user_id":    userID,
		"track_id":   track.ID(),
		"track_kind": track.Kind(),
	}).Info("Started recording track")
}

// recordTrack records a single track
func (r *Recorder) recordTrack(trackKey string, track *webrtc.TrackRemote) {
	buf := make([]byte, 1500)
	
	for {
		r.mu.RLock()
		isRecording := r.IsRecording
		r.mu.RUnlock()
		
		if !isRecording {
			break
		}

		// Read RTP packet from track
		n, _, err := track.Read(buf)
		if err != nil {
			logger.WithError(err).WithFields(map[string]interface{}{
				"meeting_id": r.MeetingUUID,
				"track_key":  trackKey,
			}).Warn("Error reading track, stopping recording")
			break
		}

		// Write RTP packet to file
		r.mu.Lock()
		if r.Writer != nil {
			// Write timestamp, track key, and data
			timestamp := time.Now().UnixNano()
			header := fmt.Sprintf("T:%d K:%s L:%d\n", timestamp, trackKey, n)
			if _, err := r.Writer.WriteString(header); err != nil {
				logger.WithError(err).Error("Failed to write track header")
			}
			if _, err := r.Writer.Write(buf[:n]); err != nil {
				logger.WithError(err).Error("Failed to write track data")
			}
		}
		r.mu.Unlock()
	}

	// Remove track from recording
	r.mu.Lock()
	delete(r.tracks, trackKey)
	r.mu.Unlock()
	
	logger.WithFields(map[string]interface{}{
		"meeting_id": r.MeetingUUID,
		"track_key":  trackKey,
	}).Info("Stopped recording track")
}

// Stop stops the recording
func (r *Recorder) Stop() error {
	r.mu.Lock()
	defer r.mu.Unlock()

	if !r.IsRecording {
		return fmt.Errorf("recording is not active")
	}

	r.IsRecording = false

	// Flush and close file
	if r.Writer != nil {
		if err := r.Writer.Flush(); err != nil {
			logger.WithError(err).Error("Failed to flush recording file")
		}
	}

	if r.File != nil {
		if err := r.File.Close(); err != nil {
			return fmt.Errorf("failed to close recording file: %w", err)
		}
	}

	duration := int(time.Since(r.StartTime).Seconds())
	
	logger.WithFields(map[string]interface{}{
		"meeting_id": r.MeetingUUID,
		"filepath":   r.Filepath,
		"duration":   duration,
		"tracks":     len(r.tracks),
	}).Info("Recording stopped")

	return nil
}

// GetDuration returns the recording duration in seconds
func (r *Recorder) GetDuration() int {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return int(time.Since(r.StartTime).Seconds())
}

// GetFileSize returns the current file size
func (r *Recorder) GetFileSize() int64 {
	r.mu.RLock()
	defer r.mu.RUnlock()
	
	if r.File == nil {
		return 0
	}
	
	stat, err := r.File.Stat()
	if err != nil {
		return 0
	}
	
	return stat.Size()
}

// GetFilepath returns the recording file path
func (r *Recorder) GetFilepath() string {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.Filepath
}

// IsActive returns whether recording is active
func (r *Recorder) IsActive() bool {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.IsRecording
}



