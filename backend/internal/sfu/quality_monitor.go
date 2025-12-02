package sfu

import (
	"log"
	"sync"
	"time"

	"github.com/pion/webrtc/v3"
)

// ConnectionQuality represents the quality metrics of a WebRTC connection
type ConnectionQuality struct {
	// Packet loss rate (0.0 to 1.0)
	PacketLossRate float64
	// Round-trip time in milliseconds
	RTT int64
	// Jitter in milliseconds
	Jitter int64
	// Available bandwidth in bps (estimated)
	AvailableBandwidth int64
	// Timestamp of the measurement
	Timestamp time.Time
}

// QualityMonitor monitors the quality of WebRTC connections
type QualityMonitor struct {
	peerID      string
	pc          *webrtc.PeerConnection
	mu          sync.RWMutex
	lastQuality *ConnectionQuality
	onQualityChange func(*ConnectionQuality)
	stopChan    chan struct{}
}

// NewQualityMonitor creates a new quality monitor for a peer connection
func NewQualityMonitor(peerID string, pc *webrtc.PeerConnection) *QualityMonitor {
	return &QualityMonitor{
		peerID:   peerID,
		pc:       pc,
		stopChan: make(chan struct{}),
	}
}

// SetOnQualityChange sets the callback for quality changes
func (qm *QualityMonitor) SetOnQualityChange(callback func(*ConnectionQuality)) {
	qm.mu.Lock()
	defer qm.mu.Unlock()
	qm.onQualityChange = callback
}

// Start starts monitoring the connection quality
func (qm *QualityMonitor) Start(interval time.Duration) {
	go qm.monitorLoop(interval)
}

// Stop stops monitoring
func (qm *QualityMonitor) Stop() {
	close(qm.stopChan)
}

// GetLastQuality returns the last measured quality
func (qm *QualityMonitor) GetLastQuality() *ConnectionQuality {
	qm.mu.RLock()
	defer qm.mu.RUnlock()
	return qm.lastQuality
}

// monitorLoop periodically collects connection quality metrics
func (qm *QualityMonitor) monitorLoop(interval time.Duration) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()

	for {
		select {
		case <-qm.stopChan:
			return
		case <-ticker.C:
			quality := qm.collectQuality()
			if quality != nil {
				qm.mu.Lock()
				qm.lastQuality = quality
				callback := qm.onQualityChange
				qm.mu.Unlock()

				if callback != nil {
					callback(quality)
				}

				// Log quality metrics
				log.Printf("Peer %s quality: loss=%.2f%%, rtt=%dms, jitter=%dms, bandwidth=%d bps",
					qm.peerID,
					quality.PacketLossRate*100,
					quality.RTT,
					quality.Jitter,
					quality.AvailableBandwidth,
				)
			}
		}
	}
}

// collectQuality collects quality metrics from the peer connection
// Note: This is a simplified implementation. In production, you would use
// the proper WebRTC stats API to get detailed metrics.
func (qm *QualityMonitor) collectQuality() *ConnectionQuality {
	if qm.pc == nil {
		return nil
	}

	// Get connection state as a basic quality indicator
	connectionState := qm.pc.ConnectionState()
	
	// Simplified quality metrics based on connection state
	// In a production implementation, you would use GetStats() to get
	// detailed RTP statistics (packet loss, jitter, RTT, etc.)
	var packetLossRate float64
	var rtt int64
	var jitter int64
	var availableBandwidth int64

	switch connectionState {
	case webrtc.PeerConnectionStateConnected:
		// Good connection - assume low packet loss
		packetLossRate = 0.01 // 1% assumed
		rtt = 50              // 50ms assumed
		jitter = 10           // 10ms assumed
		availableBandwidth = 64000 // 64 kbps for audio
	case webrtc.PeerConnectionStateConnecting:
		// Still connecting - moderate quality
		packetLossRate = 0.05
		rtt = 100
		jitter = 20
		availableBandwidth = 32000
	case webrtc.PeerConnectionStateDisconnected, webrtc.PeerConnectionStateFailed:
		// Poor connection
		packetLossRate = 0.20
		rtt = 500
		jitter = 100
		availableBandwidth = 16000
	default:
		// Unknown state
		packetLossRate = 0.10
		rtt = 200
		jitter = 50
		availableBandwidth = 32000
	}


	return &ConnectionQuality{
		PacketLossRate:     packetLossRate,
		RTT:                rtt,
		Jitter:             jitter,
		AvailableBandwidth: availableBandwidth,
		Timestamp:          time.Now(),
	}
}

