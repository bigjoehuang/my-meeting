import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../config/api_config.dart';
import '../services/auth_service.dart';

/// WebSocket 信令消息类型
enum SignalingMessageType {
  offer,
  answer,
  candidate,
  mute,
  video,
  screenShare,
  chat,
  join,
  leave,
  connected,
  meetingEnded, // 会议已结束
  kick, // 被主持人移除
  ping, // 心跳ping
  pong, // 心跳pong
  ack, // 消息确认
  signalStrength, // 信号强度
  hostTransferred, // 主持人转交
  unknown,
}

/// WebSocket 信令消息
class SignalingMessage {
  final SignalingMessageType type;
  final String from;
  final String? to;
  final String? meetingId;
  final Map<String, dynamic> data;

  SignalingMessage({
    required this.type,
    required this.from,
    this.to,
    this.meetingId,
    required this.data,
  });

  factory SignalingMessage.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    SignalingMessageType type;
    switch (typeStr) {
      case 'offer':
        type = SignalingMessageType.offer;
        break;
      case 'answer':
        type = SignalingMessageType.answer;
        break;
      case 'candidate':
        type = SignalingMessageType.candidate;
        break;
      case 'mute':
        type = SignalingMessageType.mute;
        break;
      case 'video':
        type = SignalingMessageType.video;
        break;
      case 'screen_share':
        type = SignalingMessageType.screenShare;
        break;
      case 'chat':
        type = SignalingMessageType.chat;
        break;
      case 'join':
        type = SignalingMessageType.join;
        break;
      case 'leave':
        type = SignalingMessageType.leave;
        break;
      case 'connected':
        type = SignalingMessageType.connected;
        break;
      case 'meeting_ended':
        type = SignalingMessageType.meetingEnded;
        break;
      case 'kick':
        type = SignalingMessageType.kick;
        break;
      case 'ping':
        type = SignalingMessageType.ping;
        break;
      case 'pong':
        type = SignalingMessageType.pong;
        break;
      case 'ack':
        type = SignalingMessageType.ack;
        break;
      case 'signal_strength':
        type = SignalingMessageType.signalStrength;
        break;
      case 'host_transferred':
        type = SignalingMessageType.hostTransferred;
        break;
      default:
        type = SignalingMessageType.unknown;
    }

    return SignalingMessage(
      type: type,
      from: json['from'] as String,
      to: json['to'] as String?,
      meetingId: json['meeting_id'] as String?,
      data: json['data'] as Map<String, dynamic>,
    );
  }

  Map<String, dynamic> toJson() {
    String typeStr;
    switch (type) {
      case SignalingMessageType.offer:
        typeStr = 'offer';
        break;
      case SignalingMessageType.answer:
        typeStr = 'answer';
        break;
      case SignalingMessageType.candidate:
        typeStr = 'candidate';
        break;
      case SignalingMessageType.mute:
        typeStr = 'mute';
        break;
      case SignalingMessageType.video:
        typeStr = 'video';
        break;
      case SignalingMessageType.screenShare:
        typeStr = 'screen_share';
        break;
      case SignalingMessageType.chat:
        typeStr = 'chat';
        break;
      case SignalingMessageType.join:
        typeStr = 'join';
        break;
      case SignalingMessageType.leave:
        typeStr = 'leave';
        break;
      case SignalingMessageType.connected:
        typeStr = 'connected';
        break;
      case SignalingMessageType.meetingEnded:
        typeStr = 'meeting_ended';
        break;
      case SignalingMessageType.kick:
        typeStr = 'kick';
        break;
      case SignalingMessageType.ping:
        typeStr = 'ping';
        break;
      case SignalingMessageType.pong:
        typeStr = 'pong';
        break;
      case SignalingMessageType.ack:
        typeStr = 'ack';
        break;
      default:
        typeStr = 'unknown';
    }
    return {
      'type': typeStr,
      'from': from,
      if (to != null) 'to': to,
      if (meetingId != null) 'meeting_id': meetingId,
      'data': data,
    };
  }
}

/// WebSocket 信令服务
/// 负责与后端 WebSocket 服务器通信，处理 WebRTC 信令
class SignalingService {
  final AuthService _authService;
  WebSocketChannel? _channel;
  String? _meetingId;
  bool _isConnected = false;

  // 消息流控制器
  final _messageController = StreamController<SignalingMessage>.broadcast();
  Stream<SignalingMessage> get messageStream => _messageController.stream;

  // 连接状态流控制器
  final _connectionController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionController.stream;

  SignalingService(this._authService);

  /// 重新初始化（当服务器地址改变时调用）
  /// 注意：如果当前已连接，需要先断开连接
  void reinitialize() {
    // 如果当前已连接，先断开
    if (_isConnected) {
      disconnect();
    }
    // 重新初始化会在下次连接时使用新的服务器地址
  }

  /// 是否已连接
  bool get isConnected => _isConnected;

  // 自动重连相关
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 2);
  bool _shouldAutoReconnect = false;
  
  // 心跳机制相关
  Timer? _heartbeatTimer;
  static const Duration _heartbeatInterval = Duration(seconds: 30);
  DateTime? _lastPongTime;
  DateTime? _lastPingTime; // 记录最后一次发送ping的时间
  bool _hasReceivedPong = false; // 是否已经收到过pong响应
  static const Duration _pongTimeout = Duration(seconds: 60);
  
  // 消息确认相关
  final Map<String, Completer<void>> _pendingAcks = {};
  int _messageIdCounter = 0;

  /// 连接到信令服务器
  Future<void> connect(String meetingId, {bool autoReconnect = true}) async {
    if (_isConnected && _meetingId == meetingId) {
      return; // 已经连接到同一个会议
    }

    await disconnect(); // 先断开现有连接
    
    _shouldAutoReconnect = autoReconnect;
    _reconnectAttempts = 0;

    await _doConnect(meetingId);
  }

  /// 执行连接操作
  Future<void> _doConnect(String meetingId) async {
    final token = _authService.token;
    if (token == null) {
      throw Exception('未登录，无法连接');
    }

    _meetingId = meetingId;
    final url = '${ApiConfig.wsBaseUrl}?token=$token&meeting_id=$meetingId';
    
    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));
      
      // 监听消息
      _channel!.stream.listen(
        (message) {
          try {
            final json = jsonDecode(message as String) as Map<String, dynamic>;
            final signalingMessage = SignalingMessage.fromJson(json);
            
            // 处理心跳消息
            if (signalingMessage.type == SignalingMessageType.ping) {
              // 收到ping，回复pong
              sendMessage(SignalingMessage(
                type: SignalingMessageType.pong,
                from: _authService.currentUser?.id.toString() ?? '',
                meetingId: _meetingId,
                data: {},
              ));
              return;
            } else if (signalingMessage.type == SignalingMessageType.pong) {
              // 收到pong，更新心跳时间
              _lastPongTime = DateTime.now();
              _hasReceivedPong = true; // 标记已收到pong
              _lastPingTime = null; // 清除ping时间，因为已经收到响应
              return;
            } else if (signalingMessage.type == SignalingMessageType.ack) {
              // 收到消息确认
              final messageId = signalingMessage.data['message_id'] as String?;
              if (messageId != null && _pendingAcks.containsKey(messageId)) {
                _pendingAcks[messageId]!.complete();
                _pendingAcks.remove(messageId);
              }
              return;
            }
            
            // 对于重要消息，发送确认
            if (_isImportantMessage(signalingMessage.type)) {
              _sendAck(signalingMessage.data['message_id'] as String?);
            }
            
            _messageController.add(signalingMessage);
          } catch (e) {
            debugPrint('解析消息失败: $e');
          }
        },
        onError: (error) {
          debugPrint('WebSocket 错误: $error');
          _isConnected = false;
          _connectionController.add(false);
          _scheduleReconnect();
        },
        onDone: () {
          debugPrint('WebSocket 连接关闭');
          _isConnected = false;
          _connectionController.add(false);
          _scheduleReconnect();
        },
      );

      _isConnected = true;
      _reconnectAttempts = 0; // 重置重连次数
      _lastPongTime = null; // 重置心跳时间，等待第一个pong
      _lastPingTime = null; // 重置ping时间
      _hasReceivedPong = false; // 重置pong接收标志
      _connectionController.add(true);
      
      // 启动心跳机制
      _startHeartbeat();
    } catch (e) {
      _isConnected = false;
      _connectionController.add(false);
      _scheduleReconnect();
      throw Exception('连接失败: $e');
    }
  }

  /// 安排自动重连
  void _scheduleReconnect() {
    if (!_shouldAutoReconnect || _meetingId == null) {
      return;
    }

    if (_reconnectAttempts >= _maxReconnectAttempts) {
      debugPrint('WebSocket 重连次数已达上限，停止重连');
      return;
    }

    _reconnectAttempts++;
    final delay = _reconnectDelay * _reconnectAttempts; // 指数退避
    
    debugPrint('WebSocket 将在 ${delay.inSeconds} 秒后尝试第 $_reconnectAttempts 次重连');
    
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (!_isConnected && _meetingId != null) {
        debugPrint('尝试重连 WebSocket...');
        _doConnect(_meetingId!).catchError((e) {
          debugPrint('重连失败: $e');
        });
      }
    });
  }

  /// 启动心跳机制
  void _startHeartbeat() {
    _stopHeartbeat(); // 先停止旧的定时器
    
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (!_isConnected || _meetingId == null) {
        _stopHeartbeat();
        return;
      }
      
      // 检查是否超时
      // 只有在已经收到过pong的情况下才检查超时
      // 或者如果发送了ping但超过超时时间还没收到pong
      if (_hasReceivedPong && _lastPongTime != null) {
        // 已经收到过pong，检查距离最后一次pong的时间
        final timeSinceLastPong = DateTime.now().difference(_lastPongTime!);
        if (timeSinceLastPong > _pongTimeout) {
          debugPrint('心跳超时，距离最后一次pong已超过 ${_pongTimeout.inSeconds} 秒');
          _isConnected = false;
          _connectionController.add(false);
          _scheduleReconnect();
          return;
        }
      } else if (_lastPingTime != null) {
        // 已经发送过ping但还没收到pong，检查ping发送时间
        final timeSinceLastPing = DateTime.now().difference(_lastPingTime!);
        if (timeSinceLastPing > _pongTimeout) {
          debugPrint('心跳超时，发送ping后 ${_pongTimeout.inSeconds} 秒内未收到pong响应');
          _isConnected = false;
          _connectionController.add(false);
          _scheduleReconnect();
          return;
        }
      }
      
      // 发送ping
      try {
        sendMessage(SignalingMessage(
          type: SignalingMessageType.ping,
          from: _authService.currentUser?.id.toString() ?? '',
          meetingId: _meetingId,
          data: {},
        ));
        _lastPingTime = DateTime.now(); // 记录ping发送时间
      } catch (e) {
        debugPrint('发送心跳失败: $e');
        // 如果发送失败，可能是连接已断开
        _isConnected = false;
        _connectionController.add(false);
        _scheduleReconnect();
      }
    });
  }
  
  /// 停止心跳机制
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _lastPingTime = null;
    // 注意：不重置 _lastPongTime 和 _hasReceivedPong，以便重连后可以继续使用
  }
  
  /// 判断是否是重要消息（需要确认）
  bool _isImportantMessage(SignalingMessageType type) {
    return type == SignalingMessageType.meetingEnded ||
           type == SignalingMessageType.join ||
           type == SignalingMessageType.leave;
  }
  
  /// 发送消息确认
  void _sendAck(String? messageId) {
    if (messageId == null) return;
    
    try {
      sendMessage(SignalingMessage(
        type: SignalingMessageType.ack,
        from: _authService.currentUser?.id.toString() ?? '',
        meetingId: _meetingId,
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
  
  /// 断开连接
  Future<void> disconnect() async {
    _shouldAutoReconnect = false; // 停止自动重连
    _stopHeartbeat(); // 停止心跳
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    
    // 取消所有待确认的消息
    for (var completer in _pendingAcks.values) {
      if (!completer.isCompleted) {
        completer.completeError(Exception('连接已断开'));
      }
    }
    _pendingAcks.clear();
    
    if (_channel != null) {
      await _channel!.sink.close();
      _channel = null;
    }
    _isConnected = false;
    _meetingId = null;
    _lastPongTime = null;
    _lastPingTime = null;
    _hasReceivedPong = false;
    _connectionController.add(false);
  }

  /// 发送消息
  void sendMessage(SignalingMessage message) {
    if (!_isConnected || _channel == null) {
      throw Exception('未连接到信令服务器');
    }
    _channel!.sink.add(jsonEncode(message.toJson()));
  }

  /// 发送 WebRTC offer
  void sendOffer(String sdp, String type) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.offer,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _meetingId,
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
      meetingId: _meetingId,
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
      meetingId: _meetingId,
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
      meetingId: _meetingId,
      data: {
        'content': content,
        'message_type': 'text',
      },
    ));
  }

  /// 发送静音状态
  void sendMuteStatus(bool isMuted) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.mute,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _meetingId,
      data: {
        'muted': isMuted,
      },
    ));
  }

  /// 发送视频状态
  void sendVideoStatus(bool isVideoOn) {
    sendMessage(SignalingMessage(
      type: SignalingMessageType.video,
      from: _authService.currentUser?.id.toString() ?? '',
      meetingId: _meetingId,
      data: {
        'video_on': isVideoOn,
      },
    ));
  }

  /// 清理资源
  void dispose() {
    _shouldAutoReconnect = false;
    _stopHeartbeat();
    _reconnectTimer?.cancel();
    disconnect();
    _messageController.close();
    _connectionController.close();
  }
}

