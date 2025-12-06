import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../models/meeting.dart';
import '../providers/meeting_provider.dart';
import '../providers/auth_provider.dart';
import '../utils/error_display.dart';
import '../widgets/confirm_dialog.dart';
import 'meeting/chat_area.dart';
import 'meeting/participants_area.dart';
import 'meeting/control_bar.dart';
import 'meeting/meeting_info_dialog.dart';
import 'meeting/meeting_app_bar.dart';
import 'meeting/message_controller.dart';
import 'meeting/signaling_message_handler.dart';
import 'meeting/connection_manager.dart';
import 'meeting/network_status_widget.dart';
import 'meeting/meeting_screen_utils.dart';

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

  // 控制器和管理器
  late MessageController _messageController;
  late SignalingMessageHandler _messageHandler;
  late ConnectionManager _connectionManager;

  // UI状态
  bool _showChat = false;
  bool _showParticipants = false;
  int? _currentSpeakerId;
  String _startTimeText = '';
  bool _isNetworkConnected = true; // 网络连接状态
  MeetingProvider? _meetingProvider; // 保存的 MeetingProvider 引用，用于 dispose 中安全访问

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _setupListeners();
    _loadParticipants();
    _updateStartTimeText();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 在 didChangeDependencies 中保存 Provider 引用，以便在 dispose 中安全使用
    _meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
  }

  /// 初始化控制器
  void _initializeControllers() {
    _messageController = MessageController(
      meetingId: widget.meeting.id,
      context: context,
      onMessagesChanged: () {
        if (mounted) {
          setState(() {});
        }
      },
      onNetworkStatusChanged: (isConnected) {
        // 网络状态变化时更新UI
        if (mounted) {
          setState(() {});
        }
      },
    );

    _messageHandler = SignalingMessageHandler(
      meetingId: widget.meeting.id,
      context: context,
      meeting: widget.meeting,
      onChatMessage: (message) {
        // 检查是否重复消息（避免自己发送的消息重复显示）
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        final currentUserId = authProvider.currentUser?.id ?? 0;
        
        if (message.senderUserId == currentUserId) {
          // 检查是否已经有相同内容的消息（最近2秒内）
          final now = DateTime.now();
          final recentMessage = _messageController.messages.where((m) {
            return m.senderUserId == currentUserId &&
                   m.content == message.content &&
                   (now.difference(m.sentAt).inSeconds < 2);
          }).isNotEmpty;
          
          if (recentMessage) {
            // 消息已存在，可能是自己发送的，不重复添加
            return;
          }
        }
        
        _messageController.addMessage(message, showChat: _showChat);
      },
      onUserJoin: (userId, username, nickname) {
        // 用户加入处理已在 SignalingMessageHandler 中完成
      },
      onUserLeave: (userId) {
        // 用户离开处理已在 SignalingMessageHandler 中完成
      },
      onMuteStatusChanged: (userId, isMuted, byHost) {
        // 麦克风状态变化处理已在 SignalingMessageHandler 中完成
      },
      onSignalStrengthChanged: (userId, signalStrength) {
        // 信号强度变化处理已在 SignalingMessageHandler 中完成
      },
      onHostTransferred: (oldHostId, newHostId) {
        // 主持人转交处理已在 SignalingMessageHandler 中完成
      },
      onUserKicked: (userId) {
        // 用户被移除处理已在 SignalingMessageHandler 中完成
      },
      onMeetingEnded: () {
        // 会议结束处理已在 SignalingMessageHandler 中完成
      },
      onConnectionChanged: (isConnected) {
        // 连接状态变化处理已在 ConnectionManager 中完成
      },
    );

    _connectionManager = ConnectionManager(
      context: context,
      onConnectionChanged: () {
        if (mounted) {
          setState(() {});
        }
      },
      onRestoreAudioConnection: (meetingProvider) {
        return MeetingScreenUtils.restoreAudioConnection(
          meetingProvider,
          context: context,
        );
      },
    );

    // 加载初始消息
    _messageController.loadMessages();
  }

  /// 设置监听器
  void _setupListeners() {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);

    // 设置WebSocket消息处理器
    _messageHandler.setupListeners(meetingProvider);

    // 设置连接管理器
    _connectionManager.setupConnectionListener(meetingProvider);
  }

  /// 更新会议开始时间显示
  void _updateStartTimeText() {
    final startTime = widget.meeting.startTime ?? widget.meeting.createdAt;
    setState(() {
      _startTimeText = MeetingScreenUtils.formatStartTime(startTime);
    });
  }

  /// 加载参与者列表
  Future<void> _loadParticipants() async {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    // 立即拉取最新的在线用户列表（一入会就拉取，包括麦克风状态）
    await meetingProvider.loadParticipants();
    // 自动开始定期刷新参与者列表（因为主界面显示参与者）
    meetingProvider.startParticipantsRefresh(shouldRefresh: true);
  }

  /// 结束会议（仅主持人）
  Future<void> _endMeeting() async {
    final confirmed = await ConfirmDialog.showEndMeeting(context: context);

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
        // 显示错误信息
        if (mounted && context.mounted) {
          ErrorDisplay.showError(
            context,
            meetingProvider.error,
            defaultMessage: '结束会议失败',
          );
        }
      }
    }
  }

  /// 离开会议
  Future<void> _leaveMeeting({bool isHost = false}) async {
    // 如果是主持人，提示应该结束会议
    if (isHost) {
      if (mounted && context.mounted) {
        ErrorDisplay.showWarning(
          context,
          '主持人离开会议将结束会议，请使用"结束会议"按钮',
        );
      }
      return;
    }

    final confirmed = await ConfirmDialog.showLeaveMeeting(context: context);

    if (confirmed == true && mounted && context.mounted) {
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
    _messageController.stopPeriodicRefresh();
    // 使用保存的 Provider 引用，而不是通过 context 获取（避免访问已销毁的 widget）
    _meetingProvider?.stopParticipantsRefresh();

    // 清理控制器和管理器
    _messageController.dispose();
    _messageHandler.dispose();
    _connectionManager.dispose();

    // 清理渲染器
    _localRenderer.dispose();
    for (var renderer in _remoteRenderers) {
      renderer.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 使用 listen: false 避免频繁重建，只在需要时手动获取
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);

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
            appBar: MeetingAppBar(
              meetingTitle: widget.meeting.title,
              startTimeText: _startTimeText,
              showParticipants: _showParticipants,
              showChat: _showChat,
              unreadMessageCount: _messageController.unreadCount,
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
                    _messageController.clearUnreadCount();
                    _messageController.loadMessages();
                    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
                    _messageController.startPeriodicRefresh(meetingProvider, _showChat);
                  } else {
                    _messageController.stopPeriodicRefresh();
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
                            messages: _messageController.messages,
                            scrollController: _messageController.scrollController,
                            hasMoreMessages: _messageController.hasMoreMessages,
                            isLoadingMessages: _messageController.isLoadingMessages,
                            onLoadMore: () => _messageController.loadMoreMessages(),
                            onSendMessage: (text) => _messageController.sendMessage(
                              text,
                              isNetworkConnected: _isNetworkConnected,
                            ),
                            onRetryMessage: (messageId) => _messageController.retryMessage(messageId),
                            unreadCount: _messageController.unreadCount,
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
          NetworkStatusWidget(
            onNetworkStatusChanged: (isConnected) {
              if (mounted) {
                setState(() {
                  _isNetworkConnected = isConnected;
                });
              }
            },
          ),
        ],
      ),
    );
  }
}
