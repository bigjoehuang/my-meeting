import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../services/auth_service.dart';
import 'signaling/signaling_messages.dart';
import 'signaling/signaling_connection.dart';
import 'signaling/signaling_heartbeat.dart';

/// WebSocket 信令服务
/// 负责与后端 WebSocket 服务器通信，处理 WebRTC 信令
class SignalingService {
  final AuthService _authService;
  late final SignalingConnection _connection;
  late final SignalingHeartbeat _heartbeat;

  // 消息确认相关
  final Map<String, Completer<void>> _pendingAcks = {};
  int _messageIdCounter = 0;

  // 消息流（从连接管理器获取）
  Stream<SignalingMessage> get messageStream => _connection.messageStream;

  // 连接状态流（从连接管理器获取）
  Stream<bool> get connectionStream => _connection.connectionStream;

  SignalingService(this._authService) {
    _connection = SignalingConnection(_authService);
    _heartbeat = SignalingHeartbeat(
      onSendPing: (message) => _connection.sendMessage(jsonEncode(message.toJson())),
      onConnectionStateChanged: (isConnected) {
        // 连接状态变化由连接管理器处理
      },
      onScheduleReconnect: () {
        // 重连由连接管理器处理
      },
      isConnected: () => _connection.isConnected,
      getCurrentUserId: () => _authService.currentUser?.id.toString() ?? '',
      getCurrentMeetingId: () => _connection.meetingId,
    );

    // 设置连接管理器的回调
    _connection.onPingReceived = (message) {
      // 收到ping，回复pong
      sendMessage(SignalingMessage(
        type: SignalingMessageType.pong,
        from: _authService.currentUser?.id.toString() ?? '',
        meetingId: _connection.meetingId,
        data: {},
      ));
    };

    _connection.onPongReceived = (message) {
      // 收到pong，更新心跳时间
      _heartbeat.handlePong();
    };

    _connection.onAckReceived = (message) {
      // 收到消息确认
      final messageId = message.data['message_id'] as String?;
      if (messageId != null && _pendingAcks.containsKey(messageId)) {
        _pendingAcks[messageId]!.complete();
        _pendingAcks.remove(messageId);
      }
    };

    _connection.onSendAck = (messageId) {
      _sendAck(messageId);
    };
  }

  /// 重新初始化（当服务器地址改变时调用）
  /// 注意：如果当前已连接，需要先断开连接
  void reinitialize() {
    // 如果当前已连接，先断开
    if (_connection.isConnected) {
      disconnect();
    }
    // 重新初始化会在下次连接时使用新的服务器地址
  }

  /// 是否已连接
  bool get isConnected => _connection.isConnected;

  /// 连接到信令服务器
  Future<void> connect(String meetingId, {bool autoReconnect = true}) async {
    await _connection.connect(meetingId, autoReconnect: autoReconnect);
    // 启动心跳机制
    _heartbeat.reset();
    _heartbeat.start();
  }

  /// 断开连接
  Future<void> disconnect() async {
    _heartbeat.stop();
    
    // 取消所有待确认的消息
    for (var completer in _pendingAcks.values) {
      if (!completer.isCompleted) {
        completer.completeError(Exception('连接已断开'));
      }
    }
    _pendingAcks.clear();
    
    await _connection.disconnect();
  }

  /// 发送消息
  void sendMessage(SignalingMessage message) {
    _connection.sendMessage(jsonEncode(message.toJson()));
  }

  /// 发送消息确认
  void _sendAck(String? messageId) {
    if (messageId == null) return;
    
    try {
      sendMessage(SignalingMessage(
        type: SignalingMessageType.ack,
        from: _authService.currentUser?.id.toString() ?? '',
        meetingId: _connection.meetingId,
        data: {'message_id': messageId},
      ));
    } catch (e) {
      debugPrint('发送消息确认失败: $e');
    }
  }
  
  /// 发送需要确认的消息
  Future<void> sendMessageWithAck(SignalingMessage message, {Duration timeout = const Duration(seconds: 5)}) async {
    final messageId = 'msg_${_messageIdCounter++}_${DateTime.now().millisecondsSinceEpoch}';
    message.data['message_id'] = messageId;
    
    final completer = Completer<void>();
    _pendingAcks[messageId] = completer;
    
    sendMessage(message);
    
    try {
      await completer.future.timeout(timeout);
    } catch (e) {
      _pendingAcks.remove(messageId);
      debugPrint('消息确认超时: $messageId');
      throw Exception('消息发送确认超时');
    }
  }

  /// 发送 WebRTC offer
  void sendOffer(String sdp, String type) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.offer,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _connection.meetingId,
      data: {
        'sdp': sdp,
        'type': type,
      },
    ));
  }

  /// 发送 WebRTC answer
  void sendAnswer(String sdp, String type) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.answer,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _connection.meetingId,
      data: {
        'sdp': sdp,
        'type': type,
      },
    ));
  }

  /// 发送 ICE candidate
  void sendCandidate(String candidate, int sdpMLineIndex, String sdpMid) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.candidate,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _connection.meetingId,
      data: {
        'candidate': candidate,
        'sdpMLineIndex': sdpMLineIndex,
        'sdpMid': sdpMid,
      },
    ));
  }

  /// 发送聊天消息
  void sendChatMessage(String content) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.chat,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _connection.meetingId,
      data: {
        'content': content,
        'message_type': 'text',
      },
    ));
  }

  /// 发送静音状态
  /// [isMuted] 是否静音
  /// [byHost] 是否由主持人操作，默认为 false（用户自己操作）
  void sendMuteStatus(bool isMuted, {bool byHost = false}) {
    try {
      final message = SignalingMessage(
        type: SignalingMessageType.mute,
        from: _authService.currentUser?.id.toString() ?? '',
        meetingId: _connection.meetingId,
        data: {
          'muted': isMuted,
          'by_host': byHost, // 明确标识是否为主持人操作
        },
      );
      debugPrint('📤 [信令服务] 发送麦克风状态 - 用户ID: ${message.from}, 会议ID: ${message.meetingId}, 静音: $isMuted, 主持人操作: $byHost');
      sendMessage(message);
      debugPrint('✅ [信令服务] 麦克风状态消息已发送');
    } catch (e) {
      debugPrint('❌ [信令服务] 发送麦克风状态失败: $e');
      // 不抛出异常，避免影响用户体验
    }
  }

  /// 发送视频状态
  void sendVideoStatus(bool isVideoOn) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.video,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _connection.meetingId,
      data: {
        'video_on': isVideoOn,
      },
    ));
  }

  /// 清理资源
  void dispose() {
    _heartbeat.dispose();
    _connection.dispose();
  }
}
