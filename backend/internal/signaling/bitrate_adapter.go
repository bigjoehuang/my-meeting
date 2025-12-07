package signaling

import (
	"log"

	"meeting-app/internal/config"
	"meeting-app/internal/sfu"
)

// adjustBitrateBasedOnQuality adjusts bitrate based on connection quality
func adjustBitrateBasedOnQuality(peer *sfu.Peer, quality *sfu.ConnectionQuality, cfg *config.Config) {
	// Get current audio config
	audioConfig := cfg.WebRTC.Media.Audio
	targetBitrate := audioConfig.Bitrate

	// Adjust bitrate based on quality metrics
	// If packet loss is high or RTT is high, reduce bitrate
	if quality.PacketLossRate > 0.10 { // > 10% packet loss
		// Reduce bitrate by 50% for high packet loss
		targetBitrate = targetBitrate / 2
		log.Printf("High packet loss (%.2f%%), reducing bitrate to %d bps", 
			quality.PacketLossRate*100, targetBitrate)
	} else if quality.PacketLossRate > 0.05 { // > 5% packet loss
		// Reduce bitrate by 25% for moderate packet loss
		targetBitrate = targetBitrate * 3 / 4
		log.Printf("Moderate packet loss (%.2f%%), reducing bitrate to %d bps", 
			quality.PacketLossRate*100, targetBitrate)
	}

	if quality.RTT > 300 { // > 300ms RTT
		// Reduce bitrate for high latency
		if targetBitrate > 32000 {
			targetBitrate = 32000
		}
		log.Printf("High RTT (%dms), limiting bitrate to %d bps", quality.RTT, targetBitrate)
	}

	// Ensure minimum bitrate (16 kbps for audio)
	if targetBitrate < 16000 {
		targetBitrate = 16000
	}

	// Ensure maximum bitrate (128 kbps for high-quality audio)
	if targetBitrate > 128000 {
		targetBitrate = 128000
	}

	// Note: In a full implementation, you would update the RTP sender parameters
	// to adjust the actual bitrate. This requires access to RTPSender objects
	// and calling SetParameters() with updated encoding parameters.
	// For now, we log the recommended bitrate.
	
	// In a production implementation, you would do something like:
	// senders := peer.PC.GetSenders()
	// for _, sender := range senders {
	//     if sender.Track() != nil && sender.Track().Kind() == webrtc.RTPCodecTypeAudio {
	//         params := sender.GetParameters()
	//         if len(params.Encodings) > 0 {
	//             params.Encodings[0].MaxBitrate = &targetBitrate
	//             sender.SetParameters(params)
	//         }
	//     }
	// }
	
	// 只在码率发生变化时记录日志，避免频繁打印
	// 如果目标码率与当前码率相同，且质量指标正常，则不记录日志
	if targetBitrate != audioConfig.Bitrate || 
		quality.PacketLossRate > 0.01 || // 丢包率 > 1%
		quality.RTT > 100 { // RTT > 100ms
		log.Printf("Recommended bitrate for peer %s: %d bps (current: %d bps, quality: loss=%.2f%%, rtt=%dms)", 
			peer.ID, targetBitrate, audioConfig.Bitrate, quality.PacketLossRate*100, quality.RTT)
	}
}

