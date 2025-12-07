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
	// 重要：必须保持所有媒体部分的原始顺序
	for _, line := range lines {
		// Detect audio media line (m=audio)
		if strings.HasPrefix(line, "m=audio") {
			// 如果之前有音频部分在处理，先处理它
			if inAudioSection && len(audioSection) > 0 {
				optimizedAudioSection := optimizeAudioSection(
					audioSection,
					audioCodecs,
					audioConfig,
				)
				optimizedLines = append(optimizedLines, optimizedAudioSection...)
			}
			// 开始新的音频部分
			inAudioSection = true
			audioSection = []string{line}
			audioCodecs = []CodecInfo{}
			continue
		}

		// Collect lines in audio section
		if inAudioSection {
			// End of audio section (next m= line)
			if strings.HasPrefix(line, "m=") {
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
				// 重要：这个新的 m= 行（非音频）需要被添加，但不在音频部分中
				// 所以继续到下面的逻辑处理
			} else {
				// 仍在音频部分中，收集行
				audioSection = append(audioSection, line)

				// Parse codec from rtpmap (a=rtpmap:111 opus/48000/2)
				if strings.HasPrefix(line, "a=rtpmap:") {
					codec := parseCodecFromRtpmap(line)
					if codec != nil {
						audioCodecs = append(audioCodecs, *codec)
					}
				}
				continue
			}
		}

		// Add non-audio lines as-is (包括非音频的 m= 行)
		optimizedLines = append(optimizedLines, line)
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

	// 清理重复的 mid 值，确保 SDP 格式正确
	result = cleanDuplicateMids(result)

	// 确保启用 BUNDLE 时，每个媒体部分都有 rtcp-mux
	result = ensureRtcpMuxForBundle(result)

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

// cleanDuplicateMids 清理 SDP 中重复的 mid 值，并确保每个 m= 段都有唯一的 mid
// 每个媒体部分（m=audio 或 m=video）必须有一个唯一的 mid 值
// 如果发现重复的 mid，只保留第一个，删除后续重复的
// 如果某个 m= 段没有 mid，为其添加一个唯一的 mid
func cleanDuplicateMids(sdp string) string {
	// 确定行结束符
	lineEnding := "\r\n"
	if !strings.Contains(sdp, lineEnding) {
		lineEnding = "\n"
	}

	lines := strings.Split(sdp, lineEnding)
	
	// 用于记录 mid 位置（用于日志）
	midPositions := make(map[string][]int)
	allMids := []string{}
	mediaSections := []int{} // 记录每个 m= 段的行号
	mediaSectionMids := make(map[int]string) // m= 段行号 -> mid 值

	// 第一遍：收集所有信息
	for i, line := range lines {
		if strings.HasPrefix(line, "m=") {
			mediaSections = append(mediaSections, i)
		}
		if strings.HasPrefix(line, "a=mid:") {
			midValue := strings.TrimSpace(strings.TrimPrefix(line, "a=mid:"))
			allMids = append(allMids, midValue)
			if midPositions[midValue] == nil {
				midPositions[midValue] = []int{}
			}
			midPositions[midValue] = append(midPositions[midValue], i+1) // 行号从 1 开始
			
			// 找到这个 mid 对应的 m= 段（向前查找最近的 m= 行）
			for j := i - 1; j >= 0; j-- {
				if strings.HasPrefix(lines[j], "m=") {
					mediaSectionMids[j] = midValue
					break
				}
			}
		}
	}

	// 打印完整的 SDP 和 mid 检查信息
	fmt.Printf("\n========== [后端] 完整 SDP 内容 ==========\n")
	for i, line := range lines {
		fmt.Printf("%4d: %s\n", i+1, line)
	}
	fmt.Printf("========================================\n")
	
	fmt.Printf("\n========== [后端] MID 检查结果 ==========\n")
	fmt.Printf("检测到的所有 mid 值: %v\n", allMids)
	uniqueMids := make(map[string]bool)
	for _, mid := range allMids {
		uniqueMids[mid] = true
	}
	fmt.Printf("唯一的 mid 值: %v\n", getKeys(uniqueMids))
	fmt.Printf("总 mid 数量: %d, 唯一 mid 数量: %d\n", len(allMids), len(uniqueMids))
	fmt.Printf("媒体部分数量: %d\n", len(mediaSections))
	
	// 检查每个 mid 的位置
	for mid, positions := range midPositions {
		if len(positions) > 1 {
			fmt.Printf("⚠️  发现重复的 mid \"%s\" 出现在以下行: %v\n", mid, positions)
		} else {
			fmt.Printf("✓  mid \"%s\" 出现在第 %d 行（唯一）\n", mid, positions[0])
		}
	}
	
	// 检查每个 m= 段是否有 mid
	for _, mediaLineNum := range mediaSections {
		if mid, hasMid := mediaSectionMids[mediaLineNum]; hasMid {
			fmt.Printf("✓  m= 段（第 %d 行）有 mid: %s\n", mediaLineNum+1, mid)
		} else {
			fmt.Printf("❌ m= 段（第 %d 行）缺少 mid！\n", mediaLineNum+1)
		}
	}
	fmt.Printf("========================================\n\n")

	// 第二遍：修复 SDP - 清理重复的 mid 并确保每个 m= 段都有 mid
	cleanedLines := make([]string, 0, len(lines)+len(mediaSections)) // 预留空间，可能添加 mid
	seenMids := make(map[string]bool)
	
	// 生成下一个可用的 mid 值
	nextMidIndex := 0
	getNextMid := func() string {
		// 尝试使用数字 mid（0, 1, 2...）
		for {
			midStr := fmt.Sprintf("%d", nextMidIndex)
			if !seenMids[midStr] {
				nextMidIndex++
				return midStr
			}
			nextMidIndex++
			if nextMidIndex > 100 {
				// 如果数字都用完了，使用字符串格式
				return fmt.Sprintf("mid%d", len(seenMids))
			}
		}
	}

	for i, line := range lines {
		// 检测媒体行（m=audio 或 m=video）
		if strings.HasPrefix(line, "m=") {
			cleanedLines = append(cleanedLines, line)
			
			// 检查这个 m= 段在原始 SDP 中是否有 mid
			hasMid := false
			if existingMid, exists := mediaSectionMids[i]; exists {
				// 原始有 mid，检查是否已被使用（重复）
				if !seenMids[existingMid] {
					hasMid = true
				}
			}
			
			// 如果这个 m= 段没有有效的 mid，需要添加一个
			if !hasMid {
				// 查找后续行中是否有 mid（可能在后续处理中）
				foundMid := false
				for j := i + 1; j < len(lines) && j < i+50; j++ {
					if strings.HasPrefix(lines[j], "m=") {
						break // 遇到下一个 m= 段
					}
					if strings.HasPrefix(lines[j], "a=mid:") {
						midVal := strings.TrimSpace(strings.TrimPrefix(lines[j], "a=mid:"))
						if !seenMids[midVal] {
							foundMid = true
							break
						}
					}
				}
				
				if !foundMid {
					// 需要立即添加 mid
					midValue := getNextMid()
					cleanedLines = append(cleanedLines, fmt.Sprintf("a=mid:%s", midValue))
					seenMids[midValue] = true
					fmt.Printf("✅ [后端] 为 m= 段（第 %d 行）添加缺失的 mid: %s\n", i+1, midValue)
				}
			}
			continue
		}

		// 检查是否是 mid 行
		if strings.HasPrefix(line, "a=mid:") {
			// 提取 mid 值
			midValue := strings.TrimSpace(strings.TrimPrefix(line, "a=mid:"))

			// 如果这个 mid 已经见过，跳过（但保留第一个）
			if seenMids[midValue] {
				fmt.Printf("⚠️  [后端] 跳过重复的 mid \"%s\"（第 %d 行）\n", midValue, i+1)
				continue
			}

			// 记录这个 mid 值
			seenMids[midValue] = true
			cleanedLines = append(cleanedLines, line)
			continue
		}

		// 其他行正常添加
		cleanedLines = append(cleanedLines, line)
	}

	// 最终验证：确保每个 m= 段都有 mid
	finalMediaSections := []int{}
	finalMids := make(map[int]string)
	for i, line := range cleanedLines {
		if strings.HasPrefix(line, "m=") {
			finalMediaSections = append(finalMediaSections, i)
		}
		if strings.HasPrefix(line, "a=mid:") {
			midValue := strings.TrimSpace(strings.TrimPrefix(line, "a=mid:"))
			// 向前查找对应的 m= 段
			for j := i - 1; j >= 0; j-- {
				if strings.HasPrefix(cleanedLines[j], "m=") {
					finalMids[j] = midValue
					break
				}
			}
		}
	}
	
	// 为仍然缺少 mid 的 m= 段添加 mid
	for _, mediaLineNum := range finalMediaSections {
		if _, hasMid := finalMids[mediaLineNum]; !hasMid {
			midValue := getNextMid()
			// 在 m= 行之后插入 mid（找到第一个非空行之后）
			insertPos := mediaLineNum + 1
			for insertPos < len(cleanedLines) && cleanedLines[insertPos] == "" {
				insertPos++
			}
			// 插入 mid 行
			newLines := make([]string, 0, len(cleanedLines)+1)
			newLines = append(newLines, cleanedLines[:insertPos]...)
			newLines = append(newLines, fmt.Sprintf("a=mid:%s", midValue))
			newLines = append(newLines, cleanedLines[insertPos:]...)
			cleanedLines = newLines
			seenMids[midValue] = true
			fmt.Printf("✅ [后端] 为 m= 段（第 %d 行）添加缺失的 mid: %s（插入到第 %d 行）\n", mediaLineNum+1, midValue, insertPos+1)
		}
	}

	// 如果检测到问题，记录日志
	if len(seenMids) < len(finalMediaSections) {
		fmt.Printf("⚠️  [后端] 检测到 mid 数量不足，已修复。m= 段数量: %d, mid 数量: %d\n", len(finalMediaSections), len(seenMids))
	}

	result := strings.Join(cleanedLines, lineEnding)
	
	// 如果清理后有变化，打印清理后的 SDP
	if result != sdp {
		fmt.Printf("\n========== [后端] 修复后的 SDP 内容 ==========\n")
		cleanedLines := strings.Split(result, lineEnding)
		for i, line := range cleanedLines {
			fmt.Printf("%4d: %s\n", i+1, line)
		}
		fmt.Printf("========================================\n\n")
	}
	
	return result
}

// getKeys 从 map 中获取所有 key
func getKeys(m map[string]bool) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	return keys
}

// ensureRtcpMuxForBundle 确保当启用 BUNDLE 时，每个媒体部分都有 rtcp-mux
// WebRTC 规范要求：当使用 BUNDLE 时，每个媒体部分必须启用 rtcp-mux
func ensureRtcpMuxForBundle(sdp string) string {
	// 确定行结束符
	lineEnding := "\r\n"
	if !strings.Contains(sdp, lineEnding) {
		lineEnding = "\n"
	}

	lines := strings.Split(sdp, lineEnding)
	
	// 检查是否有 BUNDLE 组
	hasBundle := false
	for _, line := range lines {
		if strings.HasPrefix(line, "a=group:BUNDLE") {
			hasBundle = true
			break
		}
	}

	// 如果没有 BUNDLE，不需要添加 rtcp-mux
	if !hasBundle {
		return sdp
	}

	fmt.Printf("\n========== [后端] BUNDLE 检查 ==========\n")
	fmt.Printf("检测到 BUNDLE 组，检查 rtcp-mux 配置\n")

	// 收集所有媒体部分的信息
	mediaSections := []int{} // m= 段的行号
	mediaSectionHasRtcpMux := make(map[int]bool) // m= 段是否有 rtcp-mux

	// 第一遍：找到所有媒体部分并检查是否有 rtcp-mux
	for i, line := range lines {
		if strings.HasPrefix(line, "m=") {
			mediaSections = append(mediaSections, i)
			mediaSectionHasRtcpMux[i] = false // 初始化为 false
		}
		if strings.HasPrefix(line, "a=rtcp-mux") {
			// 向前查找对应的 m= 段
			for j := i - 1; j >= 0; j-- {
				if strings.HasPrefix(lines[j], "m=") {
					mediaSectionHasRtcpMux[j] = true
					fmt.Printf("✓  m= 段（第 %d 行）已有 rtcp-mux\n", j+1)
					break
				}
			}
		}
	}

	// 检查哪些媒体部分缺少 rtcp-mux
	missingRtcpMux := []int{}
	for _, mediaLineNum := range mediaSections {
		if !mediaSectionHasRtcpMux[mediaLineNum] {
			missingRtcpMux = append(missingRtcpMux, mediaLineNum)
			fmt.Printf("❌ m= 段（第 %d 行）缺少 rtcp-mux\n", mediaLineNum+1)
		}
	}

	// 如果没有缺少的，直接返回
	if len(missingRtcpMux) == 0 {
		fmt.Printf("所有媒体部分都已配置 rtcp-mux\n")
		fmt.Printf("========================================\n\n")
		return sdp
	}

	// 第二遍：为缺少 rtcp-mux 的媒体部分添加
	// 使用更简单的方法：在 mid 行之后插入 rtcp-mux（如果有 mid），否则在 m= 行之后插入
	resultLines := make([]string, 0, len(lines)+len(missingRtcpMux))
	processedMissing := make(map[int]bool) // 已处理的缺少 rtcp-mux 的媒体段
	
	for i, line := range lines {
		resultLines = append(resultLines, line)
		
		// 如果这是 mid 行，检查对应的 m= 段是否需要添加 rtcp-mux
		if strings.HasPrefix(line, "a=mid:") {
			// 向前查找对应的 m= 段
			for j := i - 1; j >= 0; j-- {
				if strings.HasPrefix(lines[j], "m=") {
					// 检查这个 m= 段是否缺少 rtcp-mux
					if !mediaSectionHasRtcpMux[j] && !processedMissing[j] {
						// 检查下一行是否已经是 rtcp-mux（可能已经添加了）
						hasRtcpMuxNext := false
						if i+1 < len(lines) && strings.HasPrefix(lines[i+1], "a=rtcp-mux") {
							hasRtcpMuxNext = true
						}
						
						if !hasRtcpMuxNext {
							// 在 mid 行之后插入 rtcp-mux
							resultLines = append(resultLines, "a=rtcp-mux")
							processedMissing[j] = true
							fmt.Printf("✅ [后端] 为 m= 段（第 %d 行，mid 之后）添加 rtcp-mux\n", j+1)
						}
					}
					break
				}
			}
		}
	}
	
	// 第三遍：为没有 mid 的 m= 段添加 rtcp-mux
	for _, mediaLineNum := range missingRtcpMux {
		if !processedMissing[mediaLineNum] {
			// 这个 m= 段没有 mid，需要在 m= 行之后添加
			// 找到这个 m= 行在 resultLines 中的位置
			for i, line := range resultLines {
				if i == mediaLineNum && strings.HasPrefix(line, "m=") {
					// 在 m= 行之后插入 rtcp-mux
					// 找到插入位置（在 m= 行之后，第一个 a= 行之前）
					insertPos := i + 1
					for insertPos < len(resultLines) && !strings.HasPrefix(resultLines[insertPos], "a=") {
						insertPos++
					}
					
					// 插入 rtcp-mux
					newLines := make([]string, 0, len(resultLines)+1)
					newLines = append(newLines, resultLines[:insertPos]...)
					newLines = append(newLines, "a=rtcp-mux")
					newLines = append(newLines, resultLines[insertPos:]...)
					resultLines = newLines
					processedMissing[mediaLineNum] = true
					fmt.Printf("✅ [后端] 为 m= 段（第 %d 行，无 mid）添加 rtcp-mux\n", mediaLineNum+1)
					break
				}
			}
		}
	}

	result := strings.Join(resultLines, lineEnding)
	
	if result != sdp {
		fmt.Printf("\n========== [后端] 修复后的 SDP（rtcp-mux） ==========\n")
		cleanedLines := strings.Split(result, lineEnding)
		for i, line := range cleanedLines {
			fmt.Printf("%4d: %s\n", i+1, line)
		}
		fmt.Printf("========================================\n\n")
	}
	
	fmt.Printf("========================================\n\n")
	return result
}

// removeFromSlice 从切片中移除指定元素
func removeFromSlice(slice []int, value int) []int {
	result := []int{}
	for _, v := range slice {
		if v != value {
			result = append(result, v)
		}
	}
	return result
}

