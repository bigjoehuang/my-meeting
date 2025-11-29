package sfu

import (
	"log"
	"sync"

	"github.com/google/uuid"
)

// SFU (Selective Forwarding Unit) 选择性转发单元服务器
// SFU 是 WebRTC 媒体服务器的一种架构模式，用于多人视频会议
// 与 MCU (Multipoint Control Unit) 不同，SFU 不进行媒体流的混合或转码
// 而是直接将每个客户端的媒体流转发给其他所有客户端
// 这样每个客户端都会收到其他所有客户端的独立媒体流
type SFU struct {
	Rooms map[string]*Room // 房间映射表，key 是房间 ID，value 是房间对象
	mu    sync.RWMutex      // 读写锁，保证并发安全
}

// NewSFU 创建一个新的 SFU 服务器实例
func NewSFU() *SFU {
	return &SFU{
		Rooms: make(map[string]*Room),
	}
}

// GetOrCreateRoom 获取或创建一个房间
// 每个会议对应一个房间，房间中管理着该会议的所有参与者（Peer）
// 如果房间已存在则返回，否则创建新房间
func (s *SFU) GetOrCreateRoom(meetingID string) *Room {
	s.mu.Lock()
	defer s.mu.Unlock()
	
	// 检查房间是否已存在（通过会议 ID 查找）
	for _, room := range s.Rooms {
		if room.MeetingID == meetingID {
			return room
		}
	}
	
	// 创建新房间
	roomID := uuid.New().String()
	room := NewRoom(roomID, meetingID)
	s.Rooms[roomID] = room
	
	log.Printf("Created new room %s for meeting %s", roomID, meetingID)
	return room
}

// GetRoom 根据会议 ID 获取房间
// 返回房间对象和是否找到的布尔值
func (s *SFU) GetRoom(meetingID string) (*Room, bool) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	
	for _, room := range s.Rooms {
		if room.MeetingID == meetingID {
			return room, true
		}
	}
	return nil, false
}

// RemoveRoom 移除一个房间
// 会关闭房间中所有的 Peer 连接并清理资源
func (s *SFU) RemoveRoom(meetingID string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	
	for roomID, room := range s.Rooms {
		if room.MeetingID == meetingID {
			room.Close() // 关闭房间，清理所有 Peer 连接
			delete(s.Rooms, roomID)
			log.Printf("Removed room %s for meeting %s", roomID, meetingID)
			return
		}
	}
}

// CreatePeer 在房间中创建一个新的 Peer（参与者）
// Peer 代表一个 WebRTC 连接，用于与客户端进行媒体流传输
func (s *SFU) CreatePeer(room *Room, userID int64) (*Peer, error) {
	peerID := uuid.New().String()
	
	// 创建 Peer 连接，使用房间的 WebRTC 配置（包含 STUN/TURN 服务器）
	peer, err := NewPeer(peerID, userID, room.MeetingID, room.config)
	if err != nil {
		return nil, err
	}
	
	// 将 Peer 添加到房间中
	room.AddPeer(peer)
	return peer, nil
}

// RemovePeer 从房间中移除一个 Peer
// 如果房间变空，则自动删除房间
func (s *SFU) RemovePeer(meetingID string, peerID string) {
	room, ok := s.GetRoom(meetingID)
	if !ok {
		return
	}
	
	room.RemovePeer(peerID)
	
	// 如果房间为空，则删除房间
	if len(room.GetPeers()) == 0 {
		s.RemoveRoom(meetingID)
	}
}

