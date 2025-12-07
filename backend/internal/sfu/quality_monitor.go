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
	// Signal strength (0-4, where 0=no signal, 4=excellent)
	SignalStrength int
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

				// 只在质量指标异常时记录日志，避免频繁打印
				// 异常情况：丢包率 > 5% 或 RTT > 200ms 或 抖动 > 50ms
				if quality.PacketLossRate > 0.05 || quality.RTT > 200 || quality.Jitter > 50 {
					log.Printf("Peer %s quality degraded: loss=%.2f%%, rtt=%dms, jitter=%dms, bandwidth=%d bps",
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


	// 计算信号强度 (0-4)
	// 基于丢包率、RTT和抖动综合评估
	signalStrength := calculateSignalStrength(packetLossRate, rtt, jitter)

	return &ConnectionQuality{
		PacketLossRate:     packetLossRate,
		RTT:                rtt,
		Jitter:             jitter,
		AvailableBandwidth: availableBandwidth,
		SignalStrength:     signalStrength,
		Timestamp:          time.Now(),
	}
}

// calculateSignalStrength 根据网络质量指标计算信号强度
// 返回 0-4 的整数，其中：
// 0 = 无信号/很差
// 1 = 差
// 2 = 一般
// 3 = 良好
// 4 = 优秀
func calculateSignalStrength(packetLossRate float64, rtt int64, jitter int64) int {
	score := 4.0 // 初始分数为4（优秀）

	// 丢包率影响（0-10%为优秀，10-20%为良好，20-30%为一般，>30%为差）
	if packetLossRate > 0.30 {
		score -= 3.0 // 丢包率>30%，严重扣分
	} else if packetLossRate > 0.20 {
		score -= 2.0 // 丢包率20-30%，扣2分
	} else if packetLossRate > 0.10 {
		score -= 1.0 // 丢包率10-20%，扣1分
	} else if packetLossRate > 0.05 {
		score -= 0.5 // 丢包率5-10%，轻微扣分
	}

	// RTT影响（<50ms为优秀，50-100ms为良好，100-200ms为一般，>200ms为差）
	if rtt > 300 {
		score -= 2.0 // RTT>300ms，严重扣分
	} else if rtt > 200 {
		score -= 1.5 // RTT 200-300ms，扣1.5分
	} else if rtt > 100 {
		score -= 1.0 // RTT 100-200ms，扣1分
	} else if rtt > 50 {
		score -= 0.5 // RTT 50-100ms，轻微扣分
	}

	// 抖动影响（<20ms为优秀，20-50ms为良好，50-100ms为一般，>100ms为差）
	if jitter > 100 {
		score -= 1.5 // 抖动>100ms，严重扣分
	} else if jitter > 50 {
		score -= 1.0 // 抖动50-100ms，扣1分
	} else if jitter > 20 {
		score -= 0.5 // 抖动20-50ms，轻微扣分
	}

	// 确保分数在0-4范围内
	if score < 0 {
		score = 0
	} else if score > 4 {
		score = 4
	}

	return int(score)
}

