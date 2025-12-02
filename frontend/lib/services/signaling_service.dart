import 'dart:async';
import 'dart:convert';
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

  /// 连接到信令服务器
  Future<void> connect(String meetingId) async {
    if (_isConnected && _meetingId == meetingId) {
      return; // 已经连接到同一个会议
    }

    await disconnect(); // 先断开现有连接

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
            _messageController.add(signalingMessage);
          } catch (e) {
            print('解析消息失败: $e');
          }
        },
        onError: (error) {
          print('WebSocket 错误: $error');
          _isConnected = false;
          _connectionController.add(false);
        },
        onDone: () {
          print('WebSocket 连接关闭');
          _isConnected = false;
          _connectionController.add(false);
        },
      );

      _isConnected = true;
      _connectionController.add(true);
    } catch (e) {
      _isConnected = false;
      _connectionController.add(false);
      throw Exception('连接失败: $e');
    }
  }

  /// 断开连接
  Future<void> disconnect() async {
    if (_channel != null) {
      await _channel!.sink.close();
      _channel = null;
    }
    _isConnected = false;
    _meetingId = null;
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
    disconnect();
    _messageController.close();
    _connectionController.close();
  }
}

