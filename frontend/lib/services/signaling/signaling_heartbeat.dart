import 'dart:async';
import 'package:flutter/foundation.dart';
import 'signaling_messages.dart';

/// 心跳机制管理器
class SignalingHeartbeat {
  Timer? _heartbeatTimer;
  DateTime? _lastPongTime;
  DateTime? _lastPingTime;
  bool _hasReceivedPong = false;
  
  static const Duration _heartbeatInterval = Duration(seconds: 30);
  static const Duration _pongTimeout = Duration(seconds: 60);

  /// 发送心跳消息的回调
  void Function(SignalingMessage) onSendPing;

  /// 连接状态变化的回调
  void Function(bool) onConnectionStateChanged;

  /// 安排重连的回调
  void Function() onScheduleReconnect;

  /// 是否已连接
  bool Function() isConnected;

  /// 获取当前用户ID
  String Function() getCurrentUserId;

  /// 获取当前会议ID
  String? Function() getCurrentMeetingId;

  SignalingHeartbeat({
    required this.onSendPing,
    required this.onConnectionStateChanged,
    required this.onScheduleReconnect,
    required this.isConnected,
    required this.getCurrentUserId,
    required this.getCurrentMeetingId,
  });

  /// 启动心跳机制
  void start() {
    stop(); // 先停止旧的定时器
    
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (!isConnected() || getCurrentMeetingId() == null) {
        stop();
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
          onConnectionStateChanged(false);
          onScheduleReconnect();
          return;
        }
      } else if (_lastPingTime != null) {
        // 已经发送过ping但还没收到pong，检查ping发送时间
        final timeSinceLastPing = DateTime.now().difference(_lastPingTime!);
        if (timeSinceLastPing > _pongTimeout) {
          debugPrint('心跳超时，发送ping后 ${_pongTimeout.inSeconds} 秒内未收到pong响应');
          onConnectionStateChanged(false);
          onScheduleReconnect();
          return;
        }
      }
      
      // 发送ping
      try {
        onSendPing(SignalingMessage(
          type: SignalingMessageType.ping,
          from: getCurrentUserId(),
          meetingId: getCurrentMeetingId(),
          data: {},
        ));
        _lastPingTime = DateTime.now(); // 记录ping发送时间
      } catch (e) {
        debugPrint('发送心跳失败: $e');
        // 如果发送失败，可能是连接已断开
        onConnectionStateChanged(false);
        onScheduleReconnect();
      }
    });
  }
  
  /// 停止心跳机制
  void stop() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _lastPingTime = null;
    // 注意：不重置 _lastPongTime 和 _hasReceivedPong，以便重连后可以继续使用
  }

  /// 处理收到的pong消息
  void handlePong() {
    _lastPongTime = DateTime.now();
    _hasReceivedPong = true;
    _lastPingTime = null; // 清除ping时间，因为已经收到响应
  }

  /// 重置心跳状态（连接建立时调用）
  void reset() {
    _lastPongTime = null;
    _lastPingTime = null;
    _hasReceivedPong = false;
  }

  /// 清理资源
  void dispose() {
    stop();
  }
}










