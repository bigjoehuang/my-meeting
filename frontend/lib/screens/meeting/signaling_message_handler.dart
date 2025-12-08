import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/message.dart';
import '../../models/meeting.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../services/signaling/signaling_messages.dart';
import '../../utils/error_handler_extensions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'message_controller.dart';

/// WebSocket消息处理器
/// 负责处理所有类型的WebSocket消息，并通过回调通知主界面
class SignalingMessageHandler {
  final int meetingId;
  final WidgetRef ref;
  final Meeting meeting;
  final MessageController? messageController;
  final bool Function()? getShowChatState; // 获取聊天界面显示状态的函数
  final BuildContext? context; // 用于显示提示和导航
  final bool Function()? isMounted; // 检查 widget 是否已销毁
  final Future<void> Function()? onCleanupResources; // 清理资源（如渲染器）的回调

  // 回调接口（保留用于向后兼容，但优先使用内部实现）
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
    required this.ref,
    required this.meeting,
    this.messageController,
    this.getShowChatState,
    this.context,
    this.isMounted,
    this.onCleanupResources,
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
  void setupListeners(MeetingNotifier meetingNotifier) {
    final signalingService = meetingNotifier.signalingService;

    // 监听 WebSocket 连接状态变化
    _connectionSubscription = signalingService.connectionStream.listen((isConnected) {
      onConnectionChanged?.call(isConnected);
    });

    // 监听聊天消息和系统消息 - 实时接收，无延迟
    _messageSubscription = signalingService.messageStream.listen((message) {
      _handleMessage(message, meetingNotifier);
    });
  }

  /// 处理消息
  void _handleMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleMessage 处理消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    switch (message.type) {
      case SignalingMessageType.chat:
        _handleChatMessage(message);
        break;
      case SignalingMessageType.join:
      case SignalingMessageType.leave:
        _handleJoinLeaveMessage(message, meetingNotifier);
        break;
      case SignalingMessageType.mute:
        _handleMuteMessage(message, meetingNotifier);
        break;
      case SignalingMessageType.signalStrength:
        _handleSignalStrengthMessage(message, meetingNotifier);
        break;
      case SignalingMessageType.hostTransferred:
        _handleHostTransferredMessage(message, meetingNotifier);
        break;
      case SignalingMessageType.kick:
        _handleKickMessage(message, meetingNotifier);
        break;
      case SignalingMessageType.meetingEnded:
        _handleMeetingEndedMessage(message, meetingNotifier);
        break;
      default:
        // 忽略其他类型的消息
        debugPrint('忽略未知消息类型: ${message.type}');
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

      // 如果提供了 messageController，直接处理消息（包括重复检查）
      if (messageController != null) {
        _processChatMessage(chatMessage);
      } else {
        // 否则使用回调（向后兼容）
        onChatMessage?.call(chatMessage);
      }
    } catch (e, stackTrace) {
      debugPrint('处理聊天消息时出错: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      // 不显示错误给用户，静默失败，避免影响其他功能
    }
  }

  /// 处理聊天消息（包括重复检查）
  void _processChatMessage(ChatMessage message) {
    try {
      // 检查是否重复消息（避免自己发送的消息重复显示）
      final authState = ref.read(authNotifierProvider);
      final currentUserId = authState.currentUser?.id ?? 0;

      if (message.senderUserId == currentUserId) {
        // 检查是否已经有相同内容的消息（最近2秒内）
        final now = DateTime.now();
        final recentMessage = messageController!.messages.where((m) {
          return m.senderUserId == currentUserId &&
                 m.content == message.content &&
                 (now.difference(m.sentAt).inSeconds < 2);
        }).isNotEmpty;

        if (recentMessage) {
          // 消息已存在，可能是自己发送的，不重复添加
          debugPrint('📝 [聊天消息] 检测到重复消息，跳过添加 - 用户ID: $currentUserId, 内容: ${message.content}');
          return;
        }
      }

      // 获取聊天界面显示状态
      final showChat = getShowChatState?.call() ?? false;

      // 添加消息到控制器
      messageController!.addMessage(message, showChat: showChat);
    } catch (e) {
      // 如果 ref 已不可用，静默失败
      debugPrint('处理聊天消息时出错（可能已销毁）: $e');
    }
  }

  /// 添加系统消息（不需要重复检查）
  void _addSystemMessage(ChatMessage message) {
    if (messageController != null) {
      // 获取聊天界面显示状态
      final showChat = getShowChatState?.call() ?? false;
      messageController!.addMessage(message, showChat: showChat);
    } else {
      // 向后兼容：使用回调
      onChatMessage?.call(message);
    }
  }

  /// 处理加入/离开消息
  void _handleJoinLeaveMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleJoinLeaveMessage 处理加入/离开消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    final userIdStr = message.data['user_id'] as String?;
    final username = message.data['username'] as String? ?? '';
    final nickname = message.data['nickname'] as String? ?? username;
    final userId = int.tryParse(userIdStr ?? '') ?? 0;

    if (userId <= 0) return;

    if (message.type == SignalingMessageType.join) {
      // 输出日志：其他人加入会议
      debugPrint('👤 [会议事件] 收到用户加入通知 - 用户ID: $userId, 用户名: $username, 昵称: $nickname, 会议ID: $meetingId');
      
      // 实时添加参与者到列表（不等待API调用）
      meetingNotifier.addParticipantFromWebSocket(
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
      _addSystemMessage(systemMessage);
    } else {
      // 输出日志：其他人离开会议
      debugPrint('👋 [会议事件] 收到用户离开通知 - 用户ID: $userId, 用户名: $username, 昵称: $nickname, 会议ID: $meetingId');
      
      // 实时从列表中移除参与者（不等待API调用）
      meetingNotifier.removeParticipantFromWebSocket(userId);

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
      _addSystemMessage(systemMessage);
    }
  }

  /// 处理麦克风状态变化消息
  void _handleMuteMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleMuteMessage 处理麦克风状态变化消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    // 优先从 data['user_id'] 获取，如果没有则从 message.from 获取（容错处理）
    final userIdStr = (message.data['user_id'] as String?) ?? message.from;
    final isMuted = message.data['muted'] as bool? ?? false;
    final byHost = message.data['by_host'] as bool? ?? false;

    if (userIdStr.isEmpty) {
      debugPrint('⚠️ [麦克风状态] 无法获取用户ID，跳过处理');
      return;
    }

    final userId = int.tryParse(userIdStr);
    if (userId == null) {
      debugPrint('⚠️ [麦克风状态] 用户ID解析失败: $userIdStr');
      return;
    }

    try {
      final authState = ref.read(authNotifierProvider);
      final currentUserId = authState.currentUser?.id ?? 0;

      meetingNotifier.updateParticipantMuteStatus(userId, isMuted, byHost: byHost);
      onMuteStatusChanged?.call(userId, isMuted, byHost);

      // 如果是自己被主持人禁言，自动关闭麦克风
      if (userId == currentUserId && byHost && isMuted) {
        // 被禁言时，强制关闭麦克风
        if (!meetingNotifier.isMuted) {
          meetingNotifier.forceMute().then((_) {
            if (true) {
              // 提示由调用方处理('您已被主持人禁言，麦克风已自动关闭');
            }
          });
        }
      } else if (userId == currentUserId && byHost && !isMuted) {
        // 主持人解除禁言
        if (true) {
          // 提示由调用方处理('主持人已解除您的禁言，您可以自由控制麦克风');
        }
      }
    } catch (e) {
      // 如果 ref 已不可用，静默失败
      debugPrint('处理麦克风状态变化消息时出错（可能已销毁）: $e');
    }
  }

  /// 处理信号强度更新消息
  void _handleSignalStrengthMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleSignalStrengthMessage 处理信号强度更新消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    final userIdStr = message.data['user_id'] as String?;
    final signalStrength = message.data['signal_strength'] as int?;

    // debugPrint('📶 [信号强度] 收到信号强度消息: user_id=$userIdStr, signal_strength=$signalStrength');

    if (userIdStr == null || signalStrength == null) {
      debugPrint('⚠️ [信号强度] 消息数据不完整，跳过处理');
      return;
    }

    final userId = int.tryParse(userIdStr);
    if (userId == null) {
      debugPrint('⚠️ [信号强度] 用户ID解析失败: $userIdStr');
      return;
    }

    // debugPrint('✅ [信号强度] 更新用户 $userId 的信号强度为 $signalStrength');
    meetingNotifier.updateParticipantSignalStrength(userId, signalStrength);
    onSignalStrengthChanged?.call(userId, signalStrength);
  }

  /// 处理主持人转交消息
  void _handleHostTransferredMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleHostTransferredMessage 处理主持人转交消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    final oldHostUserId = message.data['old_host_user_id'] as int?;
    final newHostUserId = message.data['new_host_user_id'] as int?;

    if (oldHostUserId == null || newHostUserId == null) return;

    try {
      final authState = ref.read(authNotifierProvider);
      final currentUserId = authState.currentUser?.id;

      // 更新参与者角色（会议信息已在transferHost方法中更新）
      meetingNotifier.updateParticipantRole(oldHostUserId, 'participant');
      meetingNotifier.updateParticipantRole(newHostUserId, 'host');

      // 重新加载会议信息以获取最新的主持人ID
      meetingNotifier.loadParticipants().catchError((e) {
        debugPrint('重新加载参与者列表失败: $e');
      });

      // 显示系统消息
      final newHostParticipant = meetingNotifier.participants.firstWhere(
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
      _addSystemMessage(systemMessage);

      onHostTransferred?.call(oldHostUserId, newHostUserId);

      // 如果是自己被转交为主持人，显示提示
      if (currentUserId == newHostUserId && true) {
        // 提示由调用方处理('您已成为会议主持人');
      }
    } catch (e) {
      // 如果 ref 已不可用，静默失败
      debugPrint('处理主持人转交消息时出错（可能已销毁）: $e');
    }
  }

  /// 处理被移除消息
  void _handleKickMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleKickMessage 处理被移除消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    final userIdStr = message.data['user_id'] as String?;

    // 检查是否是自己被移除
    if (userIdStr == null) return;

    final userId = int.tryParse(userIdStr);
    if (userId == null) return;

    try {
      final authState = ref.read(authNotifierProvider);
      final currentUserId = authState.currentUser?.id ?? 0;

      if (userId != currentUserId) return;

      // 清理会议状态
      meetingNotifier.leaveMeeting().catchError((e) {
        debugPrint('离开会议失败: $e');
      });

      // 如果提供了 context 和清理回调，直接处理 UI 逻辑
      if (context != null && onCleanupResources != null) {
        _handleUserKicked(userId);
      } else {
        // 否则使用回调（向后兼容）
        onUserKicked?.call(userId);
      }
    } catch (e) {
      // 如果 ref 已不可用，静默失败
      debugPrint('处理被移除消息时出错（可能已销毁）: $e');
    }
  }

  /// 处理用户被移出会议
  Future<void> _handleUserKicked(int userId) async {
    // 检查 widget 是否已销毁
    if (isMounted != null && !isMounted!()) return;
    if (context == null) return;

    // 显示提示信息
    context!.showWarning('您已被主持人移出会议');

    // 延迟退出，让用户看到提示
    await Future.delayed(const Duration(seconds: 1));

    // 再次检查 widget 是否已销毁
    if (isMounted != null && !isMounted!()) return;

    // 清理资源（渲染器等）
    await onCleanupResources?.call();

    // 返回主界面
    if (isMounted != null && isMounted!() && context != null && context!.mounted) {
      Navigator.of(context!).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  /// 处理会议结束消息
  void _handleMeetingEndedMessage(SignalingMessage message, MeetingNotifier meetingNotifier) {
    debugPrint('_handleMeetingEndedMessage 处理会议结束消息 - 会议ID: $meetingId, 消息类型: ${message.type}');

    // 如果提供了 context 和清理回调，直接处理 UI 逻辑
    if (context != null && onCleanupResources != null) {
      _handleMeetingEnded(meetingNotifier);
    } else {
      // 否则使用回调（向后兼容）
      onMeetingEnded?.call();
    }
  }

  /// 处理会议结束
  Future<void> _handleMeetingEnded(MeetingNotifier meetingNotifier) async {
    // 检查 widget 是否已销毁
    if (isMounted != null && !isMounted!()) return;
    if (context == null) return;

    // 显示提示信息
    context!.showInfo('会议已结束');

    // 延迟退出，让用户看到提示
    await Future.delayed(const Duration(seconds: 1));

    // 再次检查 widget 是否已销毁
    if (isMounted != null && !isMounted!()) return;

    // 清理会议状态
    await meetingNotifier.leaveMeeting();

    // 再次检查 widget 是否已销毁
    if (isMounted != null && !isMounted!()) return;

    // 清理资源（渲染器等）
    await onCleanupResources?.call();

    // 返回主界面
    if (isMounted != null && isMounted!() && context != null && context!.mounted) {
      Navigator.of(context!).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  /// 清理资源
  void dispose() {
    _messageSubscription?.cancel();
    _connectionSubscription?.cancel();
  }
}

