import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../models/meeting.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';
import '../utils/context_extensions.dart';
import '../utils/error_handler_extensions.dart';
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
class MeetingScreen extends ConsumerStatefulWidget {
  final Meeting meeting;

  const MeetingScreen({super.key, required this.meeting});

  @override
  ConsumerState<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends ConsumerState<MeetingScreen> {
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
  bool _hasShownInvitationDialog = false; // 是否已显示邀请码对话框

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

    // 在界面加载完成后，如果是主持人且有邀请码，自动显示邀请码对话框
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasShownInvitationDialog && mounted) {
        _checkAndShowInvitationDialog();
      }
    });

  }

  /// 检查并显示邀请码对话框（仅主持人）
  void _checkAndShowInvitationDialog() {
    if (_hasShownInvitationDialog) return;

    final meetingState = ref.read(meetingNotifierProvider);
    final authState = ref.read(authNotifierProvider);
    final currentUserId = authState.currentUser?.id;

    // 检查是否是主持人
    final isHost = currentUserId != null && widget.meeting.hostUserId == currentUserId;

    // 如果是主持人且有邀请码，显示对话框
    if (isHost && meetingState.currentInvitation != null) {
      _hasShownInvitationDialog = true;
      final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => MeetingInfoDialog(
            meeting: widget.meeting,
            meetingNotifier: meetingNotifier,
          ),
        );
      }
    }
  }


  /// 初始化控制器
  void _initializeControllers() {
    debugPrint('_initializeControllers 初始化会议界面 - 会议ID: ${widget.meeting.id}');

    _messageController = MessageController(
      meetingId: widget.meeting.id,
      ref: ref,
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
      ref: ref,
      meeting: widget.meeting,
      onChatMessage: (message) {
        // 检查 widget 是否已销毁
        if (!mounted) return;
        
        // 检查是否重复消息（避免自己发送的消息重复显示）
        try {
          final authState = ref.read(authNotifierProvider);
          final currentUserId = authState.currentUser?.id ?? 0;
          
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
          
          if (mounted) {
            _messageController.addMessage(message, showChat: _showChat);
          }
        } catch (e) {
          // 如果 ref 已不可用，静默失败
          debugPrint('处理聊天消息时出错（可能已销毁）: $e');
        }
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
      onUserKicked: (userId) async {
        // 用户被移出会议，显示提示并离开会议界面
        if (!mounted) return;

        // 显示提示信息
        context.showWarning('您已被主持人移出会议');

        // 延迟退出，让用户看到提示
        await Future.delayed(const Duration(seconds: 1));

        if (!mounted) return;

        // 清理渲染器
        await _localRenderer.dispose();
        for (var renderer in _remoteRenderers) {
          await renderer.dispose();
        }

        // 返回主界面
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        }
      },
      onMeetingEnded: () async {
        // 会议已结束，显示提示并离开会议界面
        if (!mounted) return;

        // 显示提示信息
        context.showInfo('会议已结束');

        // 延迟退出，让用户看到提示
        await Future.delayed(const Duration(seconds: 1));

        if (!mounted) return;

        // 清理会议状态
        final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
        await meetingNotifier.leaveMeeting();

        if (!mounted) return;

        // 清理渲染器
        await _localRenderer.dispose();
        for (var renderer in _remoteRenderers) {
          await renderer.dispose();
        }

        // 返回主界面
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        }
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
      onRestoreAudioConnection: (meetingNotifier) {
        return MeetingScreenUtils.restoreAudioConnection(
          meetingNotifier,
          context: context,
        );
      },
    );

    // 加载初始消息
    _messageController.loadMessages();
  }

  /// 设置监听器
  void _setupListeners() {
    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);

    // 设置WebSocket消息处理器
    _messageHandler.setupListeners(meetingNotifier);

    // 设置连接管理器
    _connectionManager.setupConnectionListener(meetingNotifier);
  }

  /// 更新会议开始时间显示
  void _updateStartTimeText() {
    debugPrint('_updateStartTimeText 更新会议开始时间显示 - 会议ID: ${widget.meeting.id}');

    final startTime = widget.meeting.startTime ?? widget.meeting.createdAt;
    setState(() {
      _startTimeText = MeetingScreenUtils.formatStartTime(startTime);
    });
  }

  /// 加载参与者列表
  Future<void> _loadParticipants() async {
    debugPrint('_loadParticipants 加载会议参与者 - 会议ID: ${widget.meeting.id}');

    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);

    // 立即拉取最新的在线用户列表（一入会就拉取，包括麦克风状态）
    await meetingNotifier.loadParticipants();

    // 自动开始定期刷新参与者列表（因为主界面显示参与者）
    meetingNotifier.startParticipantsRefresh(shouldRefresh: true);
  }

  /// 结束会议（仅主持人）
  Future<void> _endMeeting() async {
    final confirmed = await ConfirmDialog.showEndMeeting(context: context);

    if (confirmed == true && mounted) {
      final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
      final success = await meetingNotifier.endMeeting();

      if (!mounted) return;

      if (success) {
        // 清理渲染器
        await _localRenderer.dispose();
        for (var renderer in _remoteRenderers) {
          await renderer.dispose();
        }

        // 返回主界面
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        }
      } else {
        // 显示错误信息
        final meetingState = ref.read(meetingNotifierProvider);
        if (mounted) {
          context.showError(
            meetingState.error,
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
      if (mounted) {
        context.showWarning(
          '主持人离开会议将结束会议，请使用"结束会议"按钮',
        );
      }
      return;
    }

    final confirmed = await ConfirmDialog.showLeaveMeeting(context: context);

    if (confirmed == true && mounted) {
      final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
      await meetingNotifier.leaveMeeting();

      if (!mounted) return;

      // 清理渲染器
      await _localRenderer.dispose();
      for (var renderer in _remoteRenderers) {
        await renderer.dispose();
      }

      // 检查 context 是否仍然有效
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    // 停止所有刷新
    _messageController.stopPeriodicRefresh();
    // 停止参与者刷新
    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
    meetingNotifier.stopParticipantsRefresh();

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
    final meetingState = ref.watch(meetingNotifierProvider);
    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);

    return PopScope(
      // 拦截返回按钮，只返回不离开会议
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        // 只返回主界面，不离开会议
        context.safeCall(() {
          Navigator.of(context).pop();
        });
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
                setState(() {
                  _showParticipants = !_showParticipants;
                });
                if (_showParticipants) {
                  meetingNotifier.loadParticipants();
                  meetingNotifier.startParticipantsRefresh(shouldRefresh: true);
                } else {
                  meetingNotifier.stopParticipantsRefresh();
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
                    _messageController.startPeriodicRefresh(meetingNotifier, _showChat);
                  } else {
                    _messageController.stopPeriodicRefresh();
                  }
                }
              },
              onShowInfo: () {
                if (meetingState.currentInvitation == null) {
                  meetingNotifier.createInvitation();
                }
                showDialog(
                  context: context,
                  builder: (ctx) => MeetingInfoDialog(
                    meeting: widget.meeting,
                    meetingNotifier: meetingNotifier,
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
                          participants: meetingState.participants,
                          currentSpeakerId: _currentSpeakerId,
                          meeting: widget.meeting,
                          meetingNotifier: meetingNotifier,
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
