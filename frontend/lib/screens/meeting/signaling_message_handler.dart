import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/message.dart';
import '../../models/meeting.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/signaling/signaling_messages.dart';
import '../../utils/error_display.dart';

/// WebSocket消息处理器
/// 负责处理所有类型的WebSocket消息，并通过回调通知主界面
class SignalingMessageHandler {
  final int meetingId;
  final BuildContext context;
  final Meeting meeting;

  // 回调接口
  void Function(ChatMessage)? onChatMessage;
  void Function(int userId, String username, String nickname)? onUserJoin;
  void Function(int userId)? onUserLeave;
  void Function(int userId, bool isMuted, bool byHost)? onMuteStatusChanged;
  void Function(int userId, int signalStrength)? onSignalStrengthChanged;
  void Function(int oldHostId, int newHostId)? onHostTransferred;
  void Function(int userId)? onUserKicked;
  void Function()? onMeetingEnded;
  void Function(bool isConnected)? onConnectionChanged;

  StreamSubscription<SignalingMessage>? _messageSubscription;
  StreamSubscription<bool>? _connectionSubscription;

  SignalingMessageHandler({
    required this.meetingId,
    required this.context,
    required this.meeting,
    this.onChatMessage,
    this.onUserJoin,
    this.onUserLeave,
    this.onMuteStatusChanged,
    this.onSignalStrengthChanged,
    this.onHostTransferred,
    this.onUserKicked,
    this.onMeetingEnded,
    this.onConnectionChanged,
  });

  /// 设置监听器
  void setupListeners(MeetingProvider meetingProvider) {
    final signalingService = meetingProvider.signalingService;

    // 监听 WebSocket 连接状态变化
    _connectionSubscription = signalingService.connectionStream.listen((isConnected) {
      onConnectionChanged?.call(isConnected);
    });

    // 监听聊天消息和系统消息 - 实时接收，无延迟
    _messageSubscription = signalingService.messageStream.listen((message) {
      _handleMessage(message, meetingProvider);
    });
  }

  /// 处理消息
  void _handleMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    switch (message.type) {
      case SignalingMessageType.chat:
        _handleChatMessage(message);
        break;
      case SignalingMessageType.join:
      case SignalingMessageType.leave:
        _handleJoinLeaveMessage(message, meetingProvider);
        break;
      case SignalingMessageType.mute:
        _handleMuteMessage(message, meetingProvider);
        break;
      case SignalingMessageType.signalStrength:
        _handleSignalStrengthMessage(message, meetingProvider);
        break;
      case SignalingMessageType.hostTransferred:
        _handleHostTransferredMessage(message, meetingProvider);
        break;
      case SignalingMessageType.kick:
        _handleKickMessage(message, meetingProvider);
        break;
      case SignalingMessageType.meetingEnded:
        _handleMeetingEndedMessage(message, meetingProvider);
        break;
      default:
        // 忽略其他类型的消息
        break;
    }
  }

  /// 处理聊天消息
  void _handleChatMessage(SignalingMessage message) {
    try {
      final messageSenderId = int.tryParse(message.from) ?? 0;

      // 验证消息内容
      final messageContent = message.data['content']?.toString() ?? '';
      if (messageContent.isEmpty) {
        debugPrint('收到空消息内容，跳过处理');
        return;
      }

      // 安全解析时间戳
      DateTime sentAt;
      try {
        final sentAtStr = message.data['sent_at']?.toString();
        if (sentAtStr != null && sentAtStr.isNotEmpty) {
          sentAt = DateTime.parse(sentAtStr);
        } else {
          sentAt = DateTime.now();
        }
      } catch (e) {
        debugPrint('解析消息时间戳失败: $e，使用当前时间');
        sentAt = DateTime.now();
      }

      // 安全解析消息ID
      int messageId;
      try {
        final idValue = message.data['id'];
        if (idValue is int) {
          messageId = idValue;
        } else if (idValue is String) {
          messageId = int.tryParse(idValue) ?? DateTime.now().millisecondsSinceEpoch;
        } else {
          messageId = DateTime.now().millisecondsSinceEpoch;
        }
      } catch (e) {
        debugPrint('解析消息ID失败: $e，使用时间戳');
        messageId = DateTime.now().millisecondsSinceEpoch;
      }

      final chatMessage = ChatMessage(
        id: messageId,
        meetingId: meetingId,
        senderUserId: messageSenderId,
        messageType: message.data['message_type']?.toString() ?? 'text',
        content: messageContent,
        sentAt: sentAt,
      );

      onChatMessage?.call(chatMessage);
    } catch (e, stackTrace) {
      debugPrint('处理聊天消息时出错: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      // 不显示错误给用户，静默失败，避免影响其他功能
    }
  }

  /// 处理加入/离开消息
  void _handleJoinLeaveMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final userIdStr = message.data['user_id'] as String?;
    final username = message.data['username'] as String? ?? '';
    final nickname = message.data['nickname'] as String? ?? username;
    final userId = int.tryParse(userIdStr ?? '') ?? 0;

    if (userId <= 0) return;

    if (message.type == SignalingMessageType.join) {
      // 实时添加参与者到列表（不等待API调用）
      meetingProvider.addParticipantFromWebSocket(
        userId: userId,
        username: username,
        nickname: nickname,
      );

      onUserJoin?.call(userId, username, nickname);

      // 添加系统消息
      final systemMessage = ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch,
        meetingId: meetingId,
        senderUserId: 0, // 系统消息
        messageType: 'system',
        content: '$nickname 加入了会议',
        sentAt: DateTime.now(),
      );
      onChatMessage?.call(systemMessage);
    } else {
      // 实时从列表中移除参与者（不等待API调用）
      meetingProvider.removeParticipantFromWebSocket(userId);

      onUserLeave?.call(userId);

      // 添加系统消息
      final systemMessage = ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch,
        meetingId: meetingId,
        senderUserId: 0, // 系统消息
        messageType: 'system',
        content: '$nickname 离开了会议',
        sentAt: DateTime.now(),
      );
      onChatMessage?.call(systemMessage);
    }
  }

  /// 处理麦克风状态变化消息
  void _handleMuteMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final userIdStr = message.data['user_id'] as String?;
    final isMuted = message.data['muted'] as bool? ?? false;
    final byHost = message.data['by_host'] as bool? ?? false;

    if (userIdStr == null) return;

    final userId = int.tryParse(userIdStr);
    if (userId == null) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id ?? 0;

    meetingProvider.updateParticipantMuteStatus(userId, isMuted, byHost: byHost);
    onMuteStatusChanged?.call(userId, isMuted, byHost);

    // 如果是自己被主持人禁言，自动关闭麦克风
    if (userId == currentUserId && byHost && isMuted) {
      // 被禁言时，强制关闭麦克风
      if (!meetingProvider.isMuted) {
        meetingProvider.forceMute().then((_) {
          if (context.mounted) {
            ErrorDisplay.showWarning(
              context,
              '您已被主持人禁言，麦克风已自动关闭',
            );
          }
        });
      }
    } else if (userId == currentUserId && byHost && !isMuted) {
      // 主持人解除禁言
      if (context.mounted) {
        ErrorDisplay.showSuccess(
          context,
          '主持人已解除您的禁言，您可以自由控制麦克风',
        );
      }
    }
  }

  /// 处理信号强度更新消息
  void _handleSignalStrengthMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final userIdStr = message.data['user_id'] as String?;
    final signalStrength = message.data['signal_strength'] as int?;

    if (userIdStr == null || signalStrength == null) return;

    final userId = int.tryParse(userIdStr);
    if (userId == null) return;

    meetingProvider.updateParticipantSignalStrength(userId, signalStrength);
    onSignalStrengthChanged?.call(userId, signalStrength);
  }

  /// 处理主持人转交消息
  void _handleHostTransferredMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final oldHostUserId = message.data['old_host_user_id'] as int?;
    final newHostUserId = message.data['new_host_user_id'] as int?;

    if (oldHostUserId == null || newHostUserId == null) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id;

    // 更新参与者角色（会议信息已在transferHost方法中更新）
    meetingProvider.updateParticipantRole(oldHostUserId, 'participant');
    meetingProvider.updateParticipantRole(newHostUserId, 'host');

    // 重新加载会议信息以获取最新的主持人ID
    meetingProvider.loadParticipants().catchError((e) {
      debugPrint('重新加载参与者列表失败: $e');
    });

    // 显示系统消息
    final newHostParticipant = meetingProvider.participants.firstWhere(
      (p) => p.userId == newHostUserId,
      orElse: () => Participant(
        userId: newHostUserId,
        username: '',
        nickname: '用户$newHostUserId',
        role: 'host',
        joinedAt: DateTime.now(),
      ),
    );

    final systemMessage = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch,
      meetingId: meetingId,
      senderUserId: 0, // 系统消息
      messageType: 'system',
      content: '主持人身份已转交给 ${newHostParticipant.nickname.isNotEmpty ? newHostParticipant.nickname : newHostParticipant.username}',
      sentAt: DateTime.now(),
    );
    onChatMessage?.call(systemMessage);

    onHostTransferred?.call(oldHostUserId, newHostUserId);

    // 如果是自己被转交为主持人，显示提示
    if (currentUserId == newHostUserId && context.mounted) {
      ErrorDisplay.showSuccess(
        context,
        '您已成为会议主持人',
      );
    }
  }

  /// 处理被移除消息
  void _handleKickMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id ?? 0;
    final userIdStr = message.data['user_id'] as String?;

    // 检查是否是自己被移除
    if (userIdStr == null) return;

    final userId = int.tryParse(userIdStr);
    if (userId == null || userId != currentUserId) return;

    onUserKicked?.call(userId);

    // 显示提示
    ErrorDisplay.showSimpleError(
      context,
      '您已被主持人移出会议',
      duration: const Duration(seconds: 3),
    );

    // 延迟退出，让用户看到提示
    Future.delayed(const Duration(seconds: 1), () async {
      if (context.mounted) {
        // 清理会议状态
        await meetingProvider.leaveMeeting();

        // 返回主页
        if (context.mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    });
  }

  /// 处理会议结束消息
  void _handleMeetingEndedMessage(SignalingMessage message, MeetingProvider meetingProvider) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id ?? 0;
    final isHost = meeting.hostUserId == currentUserId;

    onMeetingEnded?.call();

    // 显示提示
    ErrorDisplay.showWarning(
      context,
      isHost ? '会议已结束' : '会议已结束，正在退出...',
    );

    // 延迟退出，让用户看到提示
    Future.delayed(const Duration(seconds: 1), () async {
      if (context.mounted) {
        // 清理会议状态
        await meetingProvider.leaveMeeting();

        // 返回主页
        if (context.mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    });
  }

  /// 清理资源
  void dispose() {
    _messageSubscription?.cancel();
    _connectionSubscription?.cancel();
  }
}

