import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:share_plus/share_plus.dart';
import '../models/meeting.dart';
import '../providers/meeting_provider.dart';
import '../providers/auth_provider.dart';
import '../services/signaling_service.dart';
import '../services/signaling/signaling_messages.dart';
import '../services/network_service.dart';
import '../models/message.dart';
import '../widgets/avatar_widget.dart';
import '../widgets/emoji_picker_widget.dart';
import '../widgets/signal_strength_widget.dart';
import 'meeting/chat_area.dart';
import 'meeting/participants_area.dart';
import 'meeting/control_bar.dart';
import 'meeting/meeting_info_dialog.dart';
import 'meeting/meeting_screen_utils.dart';

/// 等待界面（独立的 Widget，避免频繁重建）
class _WaitingView extends StatelessWidget {
  const _WaitingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text(
            '等待其他参与者加入...',
            style: TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// AppBar（独立的 Widget，避免频繁重建）
class _MeetingAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String meetingTitle;
  final String? startTimeText; // 改为显示开始时间
  final bool showParticipants;
  final bool showChat;
  final int unreadMessageCount;
  final VoidCallback onToggleParticipants;
  final VoidCallback onToggleChat;
  final VoidCallback onShowInfo;

  const _MeetingAppBar({
    required this.meetingTitle,
    this.startTimeText,
    required this.showParticipants,
    required this.showChat,
    required this.unreadMessageCount,
    required this.onToggleParticipants,
    required this.onToggleChat,
    required this.onShowInfo,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(meetingTitle),
          if (startTimeText != null)
            Text(
              startTimeText!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.info_outline),
          // 移除 tooltip 避免 ticker 冲突
          onPressed: onShowInfo,
        ),
        // 参与者列表现在在主界面显示，不需要切换按钮
        // IconButton(
        //   icon: Icon(showParticipants ? Icons.people : Icons.people_outline),
        //   onPressed: onToggleParticipants,
        // ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              icon: Icon(showChat ? Icons.chat_bubble : Icons.chat_bubble_outline),
              // 移除 tooltip 避免 ticker 冲突
              onPressed: onToggleChat,
            ),
            // 未读消息角标
            if (unreadMessageCount > 0 && !showChat)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  child: Text(
                    unreadMessageCount > 99 ? '99+' : unreadMessageCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

/// 会议界面（包含视频和聊天）
class MeetingScreen extends StatefulWidget {
  final Meeting meeting;

  const MeetingScreen({super.key, required this.meeting});

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final List<RTCVideoRenderer> _remoteRenderers = [];
  final List<ChatMessage> _messages = [];
  final ScrollController _messageScrollController = ScrollController();
  bool _isScrolledToBottom = true; // 是否滚动到底部
  bool _showChat = false;
  bool _showParticipants = false;
  int? _lastBuildTime; // 用于限制 build 日志频率
  int _unreadMessageCount = 0; // 未读消息数量
  int? _currentSpeakerId; // 当前说话者ID
  StreamSubscription<int?>? _speakingSubscription; // 说话者状态订阅
  StreamSubscription<MediaStream?>? _localStreamSubscription;
  StreamSubscription<List<MediaStream>>? _remoteStreamsSubscription;
  StreamSubscription<SignalingMessage>? _messageSubscription;
  StreamSubscription<bool>? _connectionSubscription;
  StreamSubscription<bool>? _networkSubscription;
  String _startTimeText = ''; // 会议开始时间文本
  NetworkService? _networkService; // 网络状态服务
  bool _isNetworkConnected = true; // 网络连接状态

  /// 重试发送消息
  Future<void> _retrySendMessage(int messageId) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index == -1) return;
    
    final message = _messages[index];
    
    // 更新状态为发送中
    setState(() {
      _messages[index] = message.copyWith(sendStatus: MessageSendStatus.sending);
    });
    
    // 重新发送
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final signalingService = meetingProvider.signalingService;
    
    try {
      signalingService.sendChatMessage(message.content);
      
      try {
        await meetingProvider.apiService.sendMessage(
          widget.meeting.id,
          SendMessageRequest(messageType: message.messageType, content: message.content),
        );
        
        // 发送成功
        setState(() {
          _messages[index] = message.copyWith(sendStatus: MessageSendStatus.sent);
        });
      } catch (e) {
        debugPrint('重试发送消息失败: $e');
        setState(() {
          _messages[index] = message.copyWith(sendStatus: MessageSendStatus.failed);
        });
      }
    } catch (e) {
      debugPrint('重试发送消息失败: $e');
      setState(() {
        _messages[index] = message.copyWith(sendStatus: MessageSendStatus.failed);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _initRenderers();
    _setupListeners();
    _setupNetworkListener();
    _loadMessages();
    _loadParticipants();
    
    // 监听滚动位置变化
    _messageScrollController.addListener(_checkScrollPosition);
    
    // 初始化会议开始时间显示
    _updateStartTimeText();
  }
  
  /// 设置网络状态监听
  void _setupNetworkListener() {
    _networkService = NetworkService();
    _isNetworkConnected = _networkService!.isConnected;
    _networkSubscription = _networkService!.connectionStream.listen((isConnected) {
      if (mounted) {
        setState(() {
          _isNetworkConnected = isConnected;
        });
        
        if (!isConnected) {
          // 网络断开时显示提示
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('网络连接已断开，正在尝试重连...'),
              duration: Duration(seconds: 3),
              backgroundColor: Colors.orange,
            ),
          );
        } else {
          // 网络恢复时显示提示
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('网络连接已恢复'),
              duration: Duration(seconds: 2),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    });
  }
  
  /// 更新会议开始时间显示
  void _updateStartTimeText() {
    final startTime = widget.meeting.startTime ?? widget.meeting.createdAt;
    setState(() {
      _startTimeText = _formatStartTime(startTime);
    });
  }
  
  /// 格式化会议开始时间
  String _formatStartTime(DateTime startTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(startTime.year, startTime.month, startTime.day);
    
    if (startDate == today) {
      // 今天：显示时间
      return '开始时间: ${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    } else {
      // 其他日期：显示日期和时间
      return '开始时间: ${startTime.year}-${startTime.month.toString().padLeft(2, '0')}-${startTime.day.toString().padLeft(2, '0')} ${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _loadParticipants() async {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    // 立即拉取最新的在线用户列表（一入会就拉取，包括麦克风状态）
    await meetingProvider.loadParticipants();
    // 自动开始定期刷新参与者列表（因为主界面显示参与者）
    meetingProvider.startParticipantsRefresh(shouldRefresh: true);
  }

  Future<void> _initRenderers() async {
    // 不需要视频渲染器，因为不显示视频
    // await _localRenderer.initialize();
  }
  
  /// 恢复音频连接（重连后调用）
  Future<void> _restoreAudioConnection(MeetingProvider meetingProvider) async {
    try {
      final webrtcService = meetingProvider.webrtcService;
      
      // 等待一下确保WebSocket连接稳定
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 尝试重新初始化WebRTC连接（强制重新初始化）
      // 这会重新获取音频流并创建新的PeerConnection
      await webrtcService.initialize(forceReinitialize: true);
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 重新创建并发送offer以恢复连接
      await webrtcService.createOffer();
      
      debugPrint('✅ 音频连接已恢复');
      
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('音频连接已恢复'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('⚠️ 恢复音频连接时出错: $e');
      // 静默失败，不影响会议继续
      // 用户仍然可以继续使用会议的其他功能（聊天等）
    }
  }

  void _setupListeners() {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final webrtcService = meetingProvider.webrtcService;
    final signalingService = meetingProvider.signalingService;

    // 媒体功能已屏蔽，所有流监听都已禁用
    // 监听本地流（只在流真正变化时更新）- 已屏蔽
    /*
    webrtcService.localStreamStream.listen((stream) {
      if (mounted) {
        final currentStream = _localRenderer.srcObject;
        // 只在流真正变化时才更新
        if (stream != currentStream) {
          _localRenderer.srcObject = stream;
          // 使用 WidgetsBinding 延迟更新，避免频繁重建
          debugPrint('🟣 本地流变化，准备更新 - ${DateTime.now().millisecondsSinceEpoch}');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              debugPrint('🟣 本地流更新 setState - ${DateTime.now().millisecondsSinceEpoch}');
              setState(() {
                // 更新状态以刷新视频区域
              });
            }
          });
        }
      }
    });
    */

    // 监听远程流 - 已屏蔽媒体功能
    // 保留接口以便后续恢复
    /*
    webrtcService.remoteStreamsStream.listen((streams) async {
      // 先检查流是否真的变化了
      if (streams.length == _remoteRenderers.length) {
        // 流数量相同，可能没有变化，跳过更新
        debugPrint('🟢 远程流数量未变化，跳过更新');
        return;
      }
      
      debugPrint('🟡 远程流变化，准备更新: ${streams.length}');
      // 先清理旧的渲染器
      for (var renderer in _remoteRenderers) {
        await renderer.dispose();
      }
      
      final newRenderers = <RTCVideoRenderer>[];
      for (var stream in streams) {
        final renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = stream;
        newRenderers.add(renderer);
      }
      
      if (mounted) {
        // 使用更长的延迟，确保不会频繁触发
        Future.delayed(const Duration(milliseconds: 100), () {
          if (mounted) {
            // 使用 postFrameCallback 延迟更新，避免频繁重建
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                debugPrint('🟡 执行远程流更新 setState');
                setState(() {
                  _remoteRenderers.clear();
                  _remoteRenderers.addAll(newRenderers);
                });
              }
            });
          }
        });
      }
    });
    */
    debugPrint('⚠️ 远程流监听已屏蔽');

    // 监听 WebSocket 连接状态变化，确保在线列表实时更新
    _connectionSubscription = signalingService.connectionStream.listen((isConnected) {
      if (mounted) {
        final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
        // 连接状态变化时，立即刷新参与者列表
        if (!isConnected) {
          // 连接断开时，刷新参与者列表（移除已断开的用户）
          meetingProvider.loadParticipants().catchError((e) {
            debugPrint('连接断开后刷新参与者列表失败: $e');
          });
        } else {
          // 连接建立时（重连后），全量刷新参与者列表和会议状态
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) {
              // 检查会议状态，如果已结束则自动退出
              meetingProvider.checkMeetingStatus().then((isActive) {
                if (!isActive && mounted) {
                  // 会议已结束，显示提示并退出
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('会议已结束，正在退出...'),
                      duration: Duration(seconds: 2),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  Future.delayed(const Duration(seconds: 1), () async {
                    if (mounted) {
                      await meetingProvider.leaveMeeting();
                      if (mounted && context.mounted) {
                        Navigator.of(context).popUntil((route) => route.isFirst);
                      }
                    }
                  });
                } else {
                  // 会议仍然活跃，刷新参与者列表和状态
                  meetingProvider.loadParticipants().catchError((e) {
                    debugPrint('连接建立后刷新参与者列表失败: $e');
                  });
                  
                  // 重连后恢复音频连接
                  _restoreAudioConnection(meetingProvider).catchError((e) {
                    debugPrint('恢复音频连接失败: $e');
                  });
                }
              }).catchError((e) {
                debugPrint('检查会议状态失败: $e');
              });
            }
          });
        }
      }
    });

    // 监听聊天消息和系统消息 - 实时接收，无延迟
    _messageSubscription = signalingService.messageStream.listen((message) {
      if (message.type == SignalingMessageType.chat) {
        // 立即处理消息，无延迟，保证实时性
        // 不使用 postFrameCallback，直接更新，减少延迟
        if (mounted) {
          try {
            final authProvider = Provider.of<AuthProvider>(context, listen: false);
            final currentUserId = authProvider.currentUser?.id ?? 0;
            final messageSenderId = int.tryParse(message.from) ?? 0;
            
            // 验证消息内容
            final messageContent = message.data['content']?.toString() ?? '';
            if (messageContent.isEmpty) {
              debugPrint('收到空消息内容，跳过处理');
              return;
            }
            
            // 如果是自己的消息，检查是否已经存在（避免重复）
            if (messageSenderId == currentUserId) {
              // 检查是否已经有相同内容的消息（最近1秒内）
              final now = DateTime.now();
              final recentMessage = _messages.where((m) {
                return m.senderUserId == currentUserId &&
                       m.content == messageContent &&
                       (now.difference(m.sentAt).inSeconds < 2);
              }).isNotEmpty;
              
              if (recentMessage) {
                // 消息已存在，可能是自己发送的，不重复添加
                return;
              }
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
            
            setState(() {
              _messages.add(ChatMessage(
                id: messageId,
                meetingId: widget.meeting.id,
                senderUserId: messageSenderId,
                messageType: message.data['message_type']?.toString() ?? 'text',
                content: messageContent,
                sentAt: sentAt,
              ));
              // 如果聊天界面是关闭的，增加未读消息数量
              if (!_showChat) {
                _unreadMessageCount++;
              }
            });
            // 检查滚动位置后再决定是否滚动
            _checkScrollPosition();
            if (_isScrolledToBottom) {
              _scrollToBottom();
            }
          } catch (e, stackTrace) {
            debugPrint('处理聊天消息时出错: $e');
            debugPrint('堆栈跟踪: $stackTrace');
            // 不显示错误给用户，静默失败，避免影响其他功能
          }
        }
      } else if (message.type == SignalingMessageType.join || message.type == SignalingMessageType.leave) {
        // 处理系统消息（加入/离开）- 立即处理，无延迟
        if (mounted) {
          final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
          String content;
          
          if (message.type == SignalingMessageType.join) {
            final userIdStr = message.data['user_id'] as String?;
            final username = message.data['username'] as String? ?? '';
            final nickname = message.data['nickname'] as String? ?? username;
            final userId = int.tryParse(userIdStr ?? '') ?? 0;
            
            content = '$nickname 加入了会议';
            
            // 实时添加参与者到列表（不等待API调用）
            if (userId > 0) {
              meetingProvider.addParticipantFromWebSocket(
                userId: userId,
                username: username,
                nickname: nickname,
              );
            }
          } else {
            final userIdStr = message.data['user_id'] as String?;
            final username = message.data['username'] as String? ?? '';
            final nickname = message.data['nickname'] as String? ?? username;
            final userId = int.tryParse(userIdStr ?? '') ?? 0;
            
            content = '$nickname 离开了会议';
            
            // 实时从列表中移除参与者（不等待API调用）
            if (userId > 0) {
              meetingProvider.removeParticipantFromWebSocket(userId);
            }
          }
          
          setState(() {
            _messages.add(ChatMessage(
              id: DateTime.now().millisecondsSinceEpoch,
              meetingId: widget.meeting.id,
              senderUserId: 0, // 系统消息
              messageType: 'system',
              content: content,
              sentAt: DateTime.now(),
            ));
          });
          // 系统消息总是滚动到底部
          _isScrolledToBottom = true;
          _scrollToBottom();
        }
      } else if (message.type == SignalingMessageType.mute) {
        // 处理麦克风状态变化
        if (mounted) {
          final userIdStr = message.data['user_id'] as String?;
          final isMuted = message.data['muted'] as bool? ?? false;
          final byHost = message.data['by_host'] as bool? ?? false;
          if (userIdStr != null) {
            final userId = int.tryParse(userIdStr);
            if (userId != null) {
              final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
              final authProvider = Provider.of<AuthProvider>(context, listen: false);
              final currentUserId = authProvider.currentUser?.id ?? 0;
              
              meetingProvider.updateParticipantMuteStatus(userId, isMuted, byHost: byHost);
              
              // 如果是自己被主持人禁言，自动关闭麦克风
              if (userId == currentUserId && byHost && isMuted) {
                // 被禁言时，强制关闭麦克风
                if (!meetingProvider.isMuted) {
                  meetingProvider.forceMute().then((_) {
                    if (mounted && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('您已被主持人禁言，麦克风已自动关闭'),
                          duration: Duration(seconds: 3),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    }
                  });
                }
              } else if (userId == currentUserId && byHost && !isMuted) {
                // 主持人解除禁言
                if (mounted && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('主持人已解除您的禁言，您可以自由控制麦克风'),
                      duration: Duration(seconds: 3),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              }
            }
          }
        }
      } else if (message.type == SignalingMessageType.signalStrength) {
        // 处理信号强度更新
        if (mounted) {
          final userIdStr = message.data['user_id'] as String?;
          final signalStrength = message.data['signal_strength'] as int?;
          if (userIdStr != null && signalStrength != null) {
            final userId = int.tryParse(userIdStr);
            if (userId != null) {
              final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
              meetingProvider.updateParticipantSignalStrength(userId, signalStrength);
            }
          }
        }
      } else if (message.type == SignalingMessageType.hostTransferred) {
        // 处理主持人转交消息
        if (mounted) {
          final oldHostUserId = message.data['old_host_user_id'] as int?;
          final newHostUserId = message.data['new_host_user_id'] as int?;
          if (oldHostUserId != null && newHostUserId != null) {
            final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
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
            setState(() {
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
              _messages.add(ChatMessage(
                id: DateTime.now().millisecondsSinceEpoch,
                meetingId: widget.meeting.id,
                senderUserId: 0, // 系统消息
                messageType: 'system',
                content: '主持人身份已转交给 ${newHostParticipant.nickname.isNotEmpty ? newHostParticipant.nickname : newHostParticipant.username}',
                sentAt: DateTime.now(),
              ));
            });
            
            // 如果是自己被转交为主持人，显示提示
            if (currentUserId == newHostUserId && mounted && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('您已成为会议主持人'),
                  duration: Duration(seconds: 3),
                  backgroundColor: Colors.green,
                ),
              );
            }
          }
        }
      } else if (message.type == SignalingMessageType.kick) {
        // 处理被主持人移除的消息
        if (mounted) {
          final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
          final authProvider = Provider.of<AuthProvider>(context, listen: false);
          final currentUserId = authProvider.currentUser?.id ?? 0;
          final userIdStr = message.data['user_id'] as String?;
          
          // 检查是否是自己被移除
          if (userIdStr != null) {
            final userId = int.tryParse(userIdStr);
            if (userId == currentUserId) {
              // 显示提示
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('您已被主持人移出会议'),
                  duration: Duration(seconds: 3),
                  backgroundColor: Colors.red,
                ),
              );
              
              // 延迟退出，让用户看到提示
              Future.delayed(const Duration(seconds: 1), () async {
                if (mounted) {
                  // 清理会议状态
                  await meetingProvider.leaveMeeting();
                  
                  // 返回主页
                  if (mounted && context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                }
              });
            }
          }
        }
      } else if (message.type == SignalingMessageType.meetingEnded) {
        // 处理会议结束消息
        if (mounted) {
          final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
          final authProvider = Provider.of<AuthProvider>(context, listen: false);
          final currentUserId = authProvider.currentUser?.id ?? 0;
          final isHost = widget.meeting.hostUserId == currentUserId;
          
          // 显示提示
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isHost ? '会议已结束' : '会议已结束，正在退出...'),
              duration: const Duration(seconds: 2),
              backgroundColor: Colors.orange,
            ),
          );
          
          // 延迟退出，让用户看到提示
          Future.delayed(const Duration(seconds: 1), () async {
            if (mounted) {
              // 清理会议状态
              await meetingProvider.leaveMeeting();
              
              // 返回主页
              if (mounted && context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            }
          });
        }
      }
    });
    
    // 不自动开始定期加载消息，只在用户打开聊天时才加载
    // _loadMessagesPeriodically(meetingProvider);
  }

  bool _isLoadingMessages = false;
  bool _hasMoreMessages = true;
  int? _oldestMessageId; // 用于分页加载

  Future<void> _loadMessages({bool loadMore = false}) async {
    // 如果正在加载，避免重复请求
    if (_isLoadingMessages) {
      return;
    }

    // 加载历史消息（包括系统消息）
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    _isLoadingMessages = true;
    
    try {
      // 分页加载：每次加载30条
      const limit = 30;
      final beforeId = loadMore ? _oldestMessageId : null;
      
      final messages = await meetingProvider.apiService.getMessages(
        widget.meeting.id,
        limit: limit,
        beforeId: beforeId,
      );
      
      if (mounted) {
        // 如果没有更多消息了
        if (messages.length < limit) {
          _hasMoreMessages = false;
        }
        
        // 更新最旧的消息ID（用于下次加载）
        if (messages.isNotEmpty) {
          _oldestMessageId = messages.first.id;
        }
        
        if (loadMore) {
          // 加载更多：将新消息插入到列表开头
          setState(() {
            _messages.insertAll(0, messages.reversed);
          });
        } else {
          // 首次加载或刷新：重置状态并替换所有消息
          _hasMoreMessages = true; // 重置，因为重新加载了
          _oldestMessageId = null; // 重置
          
          final messageIds = messages.map((m) => m.id).toSet();
          final currentIds = _messages.map((m) => m.id).toSet();
          
          // 如果消息没有变化，不更新
          if (messageIds.length == currentIds.length && 
              messageIds.every((id) => currentIds.contains(id))) {
            _isLoadingMessages = false;
            return;
          }
          
          // 使用 postFrameCallback 延迟更新，避免频繁重建
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _messages.clear();
                _messages.addAll(messages);
                // 首次加载后，滚动到底部
                _isScrolledToBottom = true;
              });
              _scrollToBottom();
            }
          });
        }
      }
    } catch (e) {
      debugPrint('加载消息失败: $e');
      debugPrint('会议ID: ${widget.meeting.id}');
    } finally {
      _isLoadingMessages = false;
    }
  }
  
  /// 加载更多历史消息（滚动到顶部时触发）
  Future<void> _loadMoreMessages() async {
    if (!_isLoadingMessages && _hasMoreMessages) {
      await _loadMessages(loadMore: true);
    }
  }
  
  // 停止消息定期刷新的标志
  bool _stopMessagesRefresh = false;
  
  void _loadMessagesPeriodically(MeetingProvider meetingProvider) {
    // 如果已停止刷新，不再继续
    if (_stopMessagesRefresh) {
      return;
    }
    
    // 每60秒加载一次消息，大幅减少频繁请求
    // 只在聊天区域显示时才刷新，减少不必要的请求
    Future.delayed(const Duration(seconds: 60), () {
      if (mounted && meetingProvider.isInMeeting && _showChat && !_stopMessagesRefresh) {
        _loadMessages();
        _loadMessagesPeriodically(meetingProvider);
      } else if (mounted && meetingProvider.isInMeeting && !_stopMessagesRefresh) {
        // 即使聊天区域未显示，也定期检查（间隔更长）
        Future.delayed(const Duration(seconds: 120), () {
          if (mounted && meetingProvider.isInMeeting && !_stopMessagesRefresh) {
            _loadMessagesPeriodically(meetingProvider);
          }
        });
      }
    });
  }
  
  void _stopMessagesRefreshPeriodically() {
    _stopMessagesRefresh = true;
  }

  // 检查是否在底部
  void _checkScrollPosition() {
    if (!_messageScrollController.hasClients) {
      return;
    }
    
    final position = _messageScrollController.position;
    // 如果距离底部小于 50 像素，认为在底部
    _isScrolledToBottom = position.pixels >= position.maxScrollExtent - 50;
  }

  void _scrollToBottom() {
    // 只有在底部时才自动滚动
    if (!_isScrolledToBottom) {
      return;
    }
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _messageScrollController.hasClients) {
        _messageScrollController.animateTo(
          _messageScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    text = text.trim();
    if (text.isEmpty) return;

    // 检查网络连接
    if (!_isNetworkConnected) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('网络连接已断开，无法发送消息'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final signalingService = meetingProvider.signalingService;
    
    // 获取当前用户ID
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id ?? 0;

    // 创建临时消息ID
    final tempId = DateTime.now().millisecondsSinceEpoch;
    
    // 立即将自己的消息添加到消息列表（显示在右侧，绿色），状态为发送中
    if (mounted) {
      setState(() {
        _messages.add(ChatMessage(
          id: tempId,
          meetingId: widget.meeting.id,
          senderUserId: currentUserId,
          messageType: 'text',
          content: text,
          sentAt: DateTime.now(),
          sendStatus: MessageSendStatus.sending,
        ));
      });
      // 自己发送的消息总是滚动到底部
      _isScrolledToBottom = true;
      _scrollToBottom();
    }

    // 发送消息到服务器（通过WebSocket）
    try {
      signalingService.sendChatMessage(text);
      
      // 通过API发送消息以保存到数据库
      try {
        await meetingProvider.apiService.sendMessage(
          widget.meeting.id,
          SendMessageRequest(messageType: 'text', content: text),
        );
        
        // 发送成功，更新状态为已发送
        if (mounted) {
          setState(() {
            final index = _messages.indexWhere((m) => m.id == tempId);
            if (index != -1) {
              _messages[index] = _messages[index].copyWith(
                sendStatus: MessageSendStatus.sent,
              );
            }
          });
        }
      } catch (e) {
        // API发送失败，但WebSocket可能已发送，标记为已发送
        // 如果WebSocket也失败，会在下面catch中处理
        debugPrint('API发送消息失败，但WebSocket可能已发送: $e');
        if (mounted) {
          setState(() {
            final index = _messages.indexWhere((m) => m.id == tempId);
            if (index != -1) {
              _messages[index] = _messages[index].copyWith(
                sendStatus: MessageSendStatus.sent,
              );
            }
          });
        }
      }
    } catch (e, stackTrace) {
      // 发送失败，更新状态为失败
      debugPrint('发送消息失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      if (mounted) {
        setState(() {
          final index = _messages.indexWhere((m) => m.id == tempId);
          if (index != -1) {
            _messages[index] = _messages[index].copyWith(
              sendStatus: MessageSendStatus.failed,
            );
          }
        });
        
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('消息发送失败'),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.red,
            action: SnackBarAction(
              label: '重试',
              textColor: Colors.white,
              onPressed: () {
                _retrySendMessage(tempId);
              },
            ),
          ),
        );
      }
    }
    
  }

  /// 结束会议（仅主持人）
  Future<void> _endMeeting() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束会议'),
        content: const Text('确定要结束会议吗？结束后所有参与者将被移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('结束会议', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted && context.mounted) {
      final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
      final success = await meetingProvider.endMeeting();

      if (success) {
        // 清理渲染器
        await _localRenderer.dispose();
        for (var renderer in _remoteRenderers) {
          await renderer.dispose();
        }

        // 返回主界面
        if (mounted && context.mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        }
      } else {
        // 显示错误信息，带复制按钮
        if (mounted && context.mounted) {
          final error = meetingProvider.error ?? '结束会议失败';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: '查看详情',
                textColor: Colors.white,
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('错误详情'),
                      content: SingleChildScrollView(
                        child: SelectableText(
                          error,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      actions: [
                        TextButton.icon(
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('复制'),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: error));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('错误信息已复制到剪贴板'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('关闭'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _leaveMeeting({bool isHost = false}) async {
    // 如果是主持人，提示应该结束会议
    if (isHost) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('主持人离开会议将结束会议，请使用"结束会议"按钮'),
            duration: Duration(seconds: 3),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('离开会议'),
        content: const Text('确定要离开会议吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('离开'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
      await meetingProvider.leaveMeeting();

      // 清理渲染器
      await _localRenderer.dispose();
      for (var renderer in _remoteRenderers) {
        await renderer.dispose();
      }

      // 检查 context 是否仍然有效
      if (mounted && context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    // 停止所有刷新
    _stopMessagesRefreshPeriodically();
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    meetingProvider.stopParticipantsRefresh();
    
    // 取消所有订阅
    _localStreamSubscription?.cancel();
    _remoteStreamsSubscription?.cancel();
    _messageSubscription?.cancel();
    _connectionSubscription?.cancel();
    _networkSubscription?.cancel();
    _speakingSubscription?.cancel();
    _networkService?.dispose();
    
    // 注意：dispose 时不离开会议，只清理 UI 资源
    // 只有主动点击"离开会议"按钮时才真正离开
    _localRenderer.dispose();
    for (var renderer in _remoteRenderers) {
      renderer.dispose();
    }
    // _messageController 已移至 ChatArea 组件内部管理
    _messageScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 使用 listen: false 避免频繁重建，只在需要时手动获取
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    
    // 调试日志已完全移除，避免频繁输出
    // 如果需要调试，可以取消下面的注释
    // final now = DateTime.now().millisecondsSinceEpoch;
    // if (_lastBuildTime == null || now - _lastBuildTime! > 1000) {
    //   debugPrint('🔵 MeetingScreen.build() 被调用 - $now');
    //   _lastBuildTime = now;
    // }

    return PopScope(
      // 拦截返回按钮，只返回不离开会议
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        // 只返回主界面，不离开会议
        if (mounted && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Stack(
        children: [
          // 主内容
          Scaffold(
            appBar: _MeetingAppBar(
        meetingTitle: widget.meeting.title,
        startTimeText: _startTimeText,
        showParticipants: _showParticipants,
        showChat: _showChat,
        unreadMessageCount: _unreadMessageCount,
        onToggleParticipants: () {
          final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
          setState(() {
            _showParticipants = !_showParticipants;
          });
          if (_showParticipants) {
            meetingProvider.loadParticipants();
            meetingProvider.startParticipantsRefresh(shouldRefresh: true);
          } else {
            meetingProvider.stopParticipantsRefresh();
          }
        },
        onToggleChat: () {
          // 只在 UI 状态变化时调用 setState
          final newShowChat = !_showChat;
          if (newShowChat != _showChat) {
            setState(() {
              _showChat = newShowChat;
            });
            if (_showChat) {
              // 打开聊天界面时，清除未读消息数量
              setState(() {
                _unreadMessageCount = 0;
              });
              _stopMessagesRefresh = false; // 重置停止标志
              _loadMessages();
              final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
              _loadMessagesPeriodically(meetingProvider);
            } else {
              _stopMessagesRefreshPeriodically(); // 停止刷新
            }
          }
        },
        onShowInfo: () {
          final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
          if (meetingProvider.currentInvitation == null) {
            meetingProvider.createInvitation();
          }
          showDialog(
            context: context,
            builder: (ctx) => MeetingInfoDialog(
              meeting: widget.meeting,
              meetingProvider: meetingProvider,
            ),
          );
        },
            ),
            // 使用 RepaintBoundary 隔离 body，避免频繁重绘
            body: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 使用 LayoutBuilder 确保布局稳定
            return Row(
              children: [
                // 主界面：显示参与者列表（不显示视频）
                Expanded(
                  flex: _showChat ? 2 : 1,
                  child: ParticipantsArea(
                    participants: meetingProvider.participants,
                    currentSpeakerId: _currentSpeakerId,
                    meeting: widget.meeting,
                    meetingProvider: meetingProvider,
                  ),
                ),
                // 聊天区域
                if (_showChat)
                  SizedBox(
                    width: 300,
                    child: ChatArea(
                      messages: _messages,
                      scrollController: _messageScrollController,
                      hasMoreMessages: _hasMoreMessages,
                      isLoadingMessages: _isLoadingMessages,
                      onLoadMore: _loadMoreMessages,
                      onSendMessage: (text) => _sendMessage(text),
                      onRetryMessage: _retrySendMessage,
                      unreadCount: _unreadMessageCount,
                      showChat: _showChat,
                    ),
                  ),
              ],
            );
          },
            ),
            ),
            // 使用 RepaintBoundary 隔离 bottomNavigationBar，避免频繁重绘
            bottomNavigationBar: RepaintBoundary(
              child: ControlBar(
                meeting: widget.meeting,
                onEndMeeting: _endMeeting,
                onLeaveMeeting: () => _leaveMeeting(isHost: false),
              ),
            ),
          ),
          // 网络状态指示器
          if (!_isNetworkConnected)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                  color: Colors.orange,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.wifi_off, color: Colors.white, size: 16),
                      SizedBox(width: 8),
                      Text(
                        '网络连接已断开',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

  // _buildVideoArea 方法已移至其他组件或不再使用
  Widget _buildVideoArea(MeetingProvider meetingProvider) {
    // 视频功能已屏蔽，显示占位界面
    // final hasLocalStream = _localRenderer.srcObject != null;
    // final totalVideos = (hasLocalStream ? 1 : 0) + _remoteRenderers.length;
    
    return Container(
      color: Colors.black,
      child: const _WaitingView(),  // 始终显示等待界面，因为视频功能已屏蔽
      /* 原始视频渲染代码已注释
      child: totalVideos == 0
          ? const _WaitingView()  // 使用独立的 Widget，避免重建
          : GridView.builder(
              // 禁用滚动，避免布局移动
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                // 固定为 2 列，避免动态变化导致布局移动
                crossAxisCount: 2,
                childAspectRatio: 16 / 9,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: totalVideos,
              itemBuilder: (context, index) {
                // 如果有本地流，第一个显示本地视频
                if (hasLocalStream && index == 0) {
                  return Stack(
                    children: [
                      RTCVideoView(_localRenderer, mirror: true),
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            '我',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  );
                } else {
                  // 远程视频（如果有本地流，index 需要减 1）
                  final remoteIndex = hasLocalStream ? index - 1 : index;
                  if (remoteIndex >= 0 && remoteIndex < _remoteRenderers.length) {
                    return RTCVideoView(_remoteRenderers[remoteIndex]);
                  }
                  // 如果索引超出范围，返回空容器（不应该发生）
                  return Container();
                }
              },
            ),
      */
    );
  }

  // _buildChatArea 方法已移至 meeting/chat_area.dart 组件

  Widget _buildControlBar(MeetingProvider meetingProvider) {
    // 使用 Consumer 只监听 isMuted 和 isVideoOn 的变化
    return Consumer<MeetingProvider>(
      builder: (context, provider, child) {
        // 检查当前用户是否是主持人
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        final currentUserId = authProvider.currentUser?.id ?? 0;
        final isHost = widget.meeting.hostUserId == currentUserId;
        
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withValues(alpha: 0.2),
                spreadRadius: 1,
                blurRadius: 3,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: Icon(provider.isMuted ? Icons.mic_off : Icons.mic),
                onPressed: () async {
                  final wasMuted = provider.isMuted;
                  await provider.toggleMute();
                  // 显示 toast 提示（切换后的状态）
                  if (mounted && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(wasMuted ? '麦克风已开启' : '麦克风已禁用'),
                        duration: const Duration(seconds: 1),
                        backgroundColor: wasMuted ? Colors.green : Colors.orange,
                      ),
                    );
                  }
                },
                color: provider.isMuted ? Colors.red : Colors.blue,
              ),
              // 视频相关按钮已隐藏（第一阶段不提供视频功能）
              // 保留代码以便后续扩展
              /*
              IconButton(
                icon: Icon(
                  provider.isVideoOn 
                    ? Icons.videocam  // 开启：摄像头图标（实心）
                    : Icons.videocam_off,  // 关闭：摄像头关闭图标（带斜线）
                ),
                onPressed: () async {
                  final wasVideoOn = provider.isVideoOn;
                  await provider.toggleVideo();
                  // 显示 toast 提示（切换后的状态）
                  if (mounted && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(wasVideoOn ? '摄像头已关闭' : '摄像头已开启'),
                        duration: const Duration(seconds: 1),
                        backgroundColor: wasVideoOn ? Colors.orange : Colors.green,
                      ),
                    );
                  }
                },
                color: provider.isVideoOn ? Colors.blue : Colors.red,
                iconSize: 28,  // 稍微增大图标，使区别更明显
              ),
              IconButton(
                icon: const Icon(Icons.switch_camera),
                onPressed: () async {
                  await provider.switchCamera();
                  // 显示 toast 提示
                  if (mounted && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已切换摄像头'),
                        duration: Duration(seconds: 1),
                        backgroundColor: Colors.blue,
                      ),
                    );
                  }
                },
              ),
              */
              const Spacer(),
              // 主持人显示"结束会议"按钮，其他用户显示"离开会议"按钮
              if (isHost)
                ElevatedButton.icon(
                  onPressed: _endMeeting,
                  icon: const Icon(Icons.stop_circle),
                  label: const Text('结束会议'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                )
              else
                ElevatedButton.icon(
                  onPressed: () => _leaveMeeting(isHost: false),
                  icon: const Icon(Icons.call_end),
                  label: const Text('离开会议'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _formatTime(DateTime time) {
    return MeetingScreenUtils.formatTime(time);
  }
  
  // _buildSendStatusIcon, _showMeetingInfo, _buildInfoRow 方法已移至 meeting/meeting_info_dialog.dart 组件

  String _formatDateTime(DateTime dateTime) {
    return MeetingScreenUtils.formatDateTime(dateTime);
  }
  
  /// 判断参与者是否在线（通过WebSocket连接状态）
  bool _isParticipantOnline(int userId, MeetingProvider meetingProvider) {
    // 如果WebSocket已连接，且参与者列表中有该用户，则认为在线
    // 注意：这是一个简化的实现，实际应该通过后端的心跳机制来判断
    final signalingService = meetingProvider.signalingService;
    return signalingService.isConnected;
  }
  
  /// 分享邀请码
  Future<void> _shareInvitation(String inviteCode) async {
    try {
      final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
      final meeting = meetingProvider.currentMeeting;
      final meetingTitle = meeting?.title ?? '会议';
      
      final shareText = '邀请您加入会议：$meetingTitle\n\n邀请码：$inviteCode\n\n请在应用中输入邀请码加入会议。';
      
      await Share.share(shareText, subject: '会议邀请');
    } catch (e) {
      debugPrint('分享失败: $e');
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('分享失败，请稍后重试'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // _buildParticipantsArea 方法已移至 meeting/participants_area.dart 组件
}
