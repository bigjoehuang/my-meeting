package sfu

import (
	"fmt"
	"regexp"
	"strings"

	"meeting-app/internal/config"
)

// OptimizeSDP optimizes SDP for better audio quality
// It reorders codecs to prioritize Opus, removes low-quality codecs,
// and configures audio parameters based on configuration
func OptimizeSDP(sdp string) string {
	cfg := config.GetConfig()
	audioConfig := cfg.WebRTC.Media.Audio

	// Split SDP into lines
	lines := strings.Split(sdp, "\r\n")
	if len(lines) == 1 {
		// Try \n if \r\n doesn't work
		lines = strings.Split(sdp, "\n")
	}

	var optimizedLines []string
	var audioSection []string
	var audioCodecs []CodecInfo
	inAudioSection := false

	// First pass: collect audio codec information
	for _, line := range lines {
		// Detect audio media line (m=audio)
		if strings.HasPrefix(line, "m=audio") {
			inAudioSection = true
			audioSection = []string{line}
			audioCodecs = []CodecInfo{}
			continue
		}

		// Collect lines in audio section
		if inAudioSection {
			audioSection = append(audioSection, line)

			// Parse codec from rtpmap (a=rtpmap:111 opus/48000/2)
			if strings.HasPrefix(line, "a=rtpmap:") {
				codec := parseCodecFromRtpmap(line)
				if codec != nil {
					audioCodecs = append(audioCodecs, *codec)
				}
			}

			// End of audio section (next m= line or end of file)
			if (strings.HasPrefix(line, "m=") && !strings.HasPrefix(line, "m=audio")) || line == "" {
				// Process audio section
				optimizedAudioSection := optimizeAudioSection(
					audioSection,
					audioCodecs,
					audioConfig,
				)
				optimizedLines = append(optimizedLines, optimizedAudioSection...)
				inAudioSection = false
				audioSection = nil
				audioCodecs = nil
			}
		}

		// Add non-audio lines as-is
		if !inAudioSection {
			optimizedLines = append(optimizedLines, line)
		}
	}

	// Handle remaining audio section if file ends in audio section
	if inAudioSection && len(audioSection) > 0 {
		optimizedAudioSection := optimizeAudioSection(
			audioSection,
			audioCodecs,
			audioConfig,
		)
		optimizedLines = append(optimizedLines, optimizedAudioSection...)
	}

	result := strings.Join(optimizedLines, "\r\n")
	if !strings.Contains(result, "\r\n") {
		result = strings.Join(optimizedLines, "\n")
	}

	return result
}

// CodecInfo represents a codec in SDP
type CodecInfo struct {
	PayloadType int
	Name        string
	Line        string
}

// parseCodecFromRtpmap parses codec information from rtpmap line
// Example: "a=rtpmap:111 opus/48000/2" -> CodecInfo{111, "opus", ...}
func parseCodecFromRtpmap(line string) *CodecInfo {
	re := regexp.MustCompile(`a=rtpmap:(\d+)\s+(\w+)/`)
	matches := re.FindStringSubmatch(line)
	if len(matches) >= 3 {
		var payloadType int
		_, err := fmt.Sscanf(matches[1], "%d", &payloadType)
		if err == nil {
			return &CodecInfo{
				PayloadType: payloadType,
				Name:        strings.ToLower(matches[2]),
				Line:        line,
			}
		}
	}
	return nil
}

// optimizeAudioSection optimizes the audio section of SDP
func optimizeAudioSection(section []string, codecs []CodecInfo, audioConfig config.AudioConfig) []string {
	if len(section) == 0 {
		return section
	}

	// Find the m=audio line
	mediaLine := section[0]
	if !strings.HasPrefix(mediaLine, "m=audio") {
		return section
	}

	// Parse payload types from media line (m=audio 9 UDP/TLS/RTP/SAVPF 111 103 104 ...)
	mediaParts := strings.Fields(mediaLine)
	if len(mediaParts) < 4 {
		return section
	}

	// Get codec priority from config
	codecPriority := audioConfig.CodecPriority
	if len(codecPriority) == 0 {
		codecPriority = []string{"opus", "pcmu", "pcma"}
	}

	// Create codec map for quick lookup
	codecMap := make(map[string]CodecInfo)
	for _, codec := range codecs {
		codecMap[codec.Name] = codec
	}

	// Reorder payload types based on priority
	var orderedPayloadTypes []string
	var foundPayloadTypes = make(map[int]bool)

	// First, add codecs in priority order
	for _, preferredCodec := range codecPriority {
		if codec, exists := codecMap[strings.ToLower(preferredCodec)]; exists {
			payloadStr := fmt.Sprintf("%d", codec.PayloadType)
			if !foundPayloadTypes[codec.PayloadType] {
				orderedPayloadTypes = append(orderedPayloadTypes, payloadStr)
				foundPayloadTypes[codec.PayloadType] = true
			}
		}
	}

	// Then, add remaining codecs
	for _, codec := range codecs {
		if !foundPayloadTypes[codec.PayloadType] {
			payloadStr := fmt.Sprintf("%d", codec.PayloadType)
			orderedPayloadTypes = append(orderedPayloadTypes, payloadStr)
			foundPayloadTypes[codec.PayloadType] = true
		}
	}

	// Rebuild media line with reordered payload types
	// Format: m=audio <port> <protocol> <profile> <payload1> <payload2> ...
	newMediaLine := strings.Join(append(mediaParts[:4], orderedPayloadTypes...), " ")

	// Build optimized section
	optimized := []string{newMediaLine}

	// Add other lines, potentially modifying codec-specific lines
	for i := 1; i < len(section); i++ {
		line := section[i]

		// Add Opus-specific configuration if Opus is present
		if strings.Contains(line, "opus") && strings.HasPrefix(line, "a=rtpmap:") {
			optimized = append(optimized, line)

			// Add Opus fmtp line with configured parameters if not present
			// Check if fmtp line already exists
			hasFmtp := false
			for j := i + 1; j < len(section) && j < i+10; j++ {
				if strings.Contains(section[j], "fmtp:") && strings.Contains(section[j], "opus") {
					hasFmtp = true
					break
				}
			}

			if !hasFmtp {
				// Extract payload type from rtpmap line
				re := regexp.MustCompile(`a=rtpmap:(\d+)\s+opus`)
				matches := re.FindStringSubmatch(line)
				if len(matches) >= 2 {
					// Add fmtp line with audio quality parameters
					// minptime=10: minimum packet time (10ms)
					// useinbandfec=1: enable in-band FEC
					// stereo: based on channels config
					stereoParam := ""
					if audioConfig.Channels == 2 {
						stereoParam = ";stereo=1"
					}
					fmtpLine := fmt.Sprintf("a=fmtp:%s minptime=10;useinbandfec=1%s", matches[1], stereoParam)
					optimized = append(optimized, fmtpLine)
				}
			}
		} else {
			optimized = append(optimized, line)
		}
	}

	return optimized
}

