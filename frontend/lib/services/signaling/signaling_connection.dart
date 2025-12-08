import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../config/api_config.dart';
import '../../services/auth_service.dart';
import 'signaling_messages.dart';

/// 连接管理器
class SignalingConnection {
  final AuthService _authService;
  WebSocketChannel? _channel;
  String? _meetingId;
  bool _isConnected = false;

  // 消息流控制器
  final StreamController<SignalingMessage> _messageController = StreamController<SignalingMessage>.broadcast();
  Stream<SignalingMessage> get messageStream => _messageController.stream;

  // 连接状态流控制器
  final StreamController<bool> _connectionController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionController.stream;

  // 自动重连相关
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 2);
  bool _shouldAutoReconnect = false;

  // 回调函数
  void Function(SignalingMessage)? onPingReceived;
  void Function(SignalingMessage)? onPongReceived;
  void Function(SignalingMessage)? onAckReceived;
  void Function(SignalingMessage)? onImportantMessage;
  void Function(String?)? onSendAck;

  SignalingConnection(this._authService);

  /// 是否已连接
  bool get isConnected => _isConnected;

  /// 获取当前会议ID
  String? get meetingId => _meetingId;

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
              if (onPingReceived != null) {
                onPingReceived!(signalingMessage);
              }
              return;
            } else if (signalingMessage.type == SignalingMessageType.pong) {
              // 收到pong，通知心跳管理器
              if (onPongReceived != null) {
                onPongReceived!(signalingMessage);
              }
              return;
            } else if (signalingMessage.type == SignalingMessageType.ack) {
              // 收到消息确认
              if (onAckReceived != null) {
                onAckReceived!(signalingMessage);
              }
              return;
            }
            
            // 对于重要消息，发送确认
            if (_isImportantMessage(signalingMessage.type)) {
              if (onSendAck != null) {
                onSendAck!(signalingMessage.data['message_id'] as String?);
              }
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
      _connectionController.add(true);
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

  /// 判断是否是重要消息（需要确认）
  bool _isImportantMessage(SignalingMessageType type) {
    return type == SignalingMessageType.meetingEnded ||
           type == SignalingMessageType.join ||
           type == SignalingMessageType.leave;
  }

  /// 断开连接
  Future<void> disconnect() async {
    _shouldAutoReconnect = false; // 停止自动重连
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    
    if (_channel != null) {
      await _channel!.sink.close();
      _channel = null;
    }
    _isConnected = false;
    _meetingId = null;
    _connectionController.add(false);
  }

  /// 发送消息
  void sendMessage(String message) {
    if (!_isConnected || _channel == null) {
      throw Exception('未连接到信令服务器');
    }
    _channel!.sink.add(message);
  }

  /// 清理资源
  void dispose() {
    _shouldAutoReconnect = false;
    disconnect();
    _messageController.close();
    _connectionController.close();
  }
}










