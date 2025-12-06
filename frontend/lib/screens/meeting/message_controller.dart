import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/message.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/auth_provider.dart';
import '../../utils/error_display.dart';

/// 消息控制器
/// 负责管理消息的加载、发送、重试和状态管理
class MessageController {
  final int meetingId;
  final BuildContext context;
  final VoidCallback? onMessagesChanged;
  final ValueChanged<bool>? onNetworkStatusChanged;

  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();
  bool _isScrolledToBottom = true;
  int _unreadMessageCount = 0;
  bool _isLoadingMessages = false;
  bool _hasMoreMessages = true;
  int? _oldestMessageId;
  bool _stopMessagesRefresh = false;

  MessageController({
    required this.meetingId,
    required this.context,
    this.onMessagesChanged,
    this.onNetworkStatusChanged,
  }) {
    // 监听滚动位置变化
    _scrollController.addListener(_checkScrollPosition);
  }

  /// 获取消息列表
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  /// 获取未读消息数量
  int get unreadCount => _unreadMessageCount;

  /// 获取滚动控制器
  ScrollController get scrollController => _scrollController;

  /// 是否正在加载消息
  bool get isLoadingMessages => _isLoadingMessages;

  /// 是否还有更多消息
  bool get hasMoreMessages => _hasMoreMessages;

  /// 检查是否在底部
  void _checkScrollPosition() {
    if (!_scrollController.hasClients) {
      return;
    }

    final position = _scrollController.position;
    // 如果距离底部小于 50 像素，认为在底部
    _isScrolledToBottom = position.pixels >= position.maxScrollExtent - 50;
  }

  /// 滚动到底部
  void _scrollToBottom() {
    // 只有在底部时才自动滚动
    if (!_isScrolledToBottom) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// 加载消息
  Future<void> loadMessages({bool loadMore = false}) async {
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
        meetingId,
        limit: limit,
        beforeId: beforeId,
      );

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
        _messages.insertAll(0, messages.reversed);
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
          _messages.clear();
          _messages.addAll(messages);
          // 首次加载后，滚动到底部
          _isScrolledToBottom = true;
          _scrollToBottom();
          onMessagesChanged?.call();
        });
        return;
      }

      onMessagesChanged?.call();
    } catch (e) {
      debugPrint('加载消息失败: $e');
      debugPrint('会议ID: $meetingId');
    } finally {
      _isLoadingMessages = false;
    }
  }

  /// 加载更多历史消息（滚动到顶部时触发）
  Future<void> loadMoreMessages() async {
    if (!_isLoadingMessages && _hasMoreMessages) {
      await loadMessages(loadMore: true);
    }
  }

  /// 发送消息
  Future<void> sendMessage(String text, {bool isNetworkConnected = true}) async {
    text = text.trim();
    if (text.isEmpty) return;

    // 检查网络连接
    if (!isNetworkConnected) {
      if (context.mounted) {
        ErrorDisplay.showSimpleError(
          context,
          '网络连接已断开，无法发送消息',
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
    _messages.add(ChatMessage(
      id: tempId,
      meetingId: meetingId,
      senderUserId: currentUserId,
      messageType: 'text',
      content: text,
      sentAt: DateTime.now(),
      sendStatus: MessageSendStatus.sending,
    ));
    // 自己发送的消息总是滚动到底部
    _isScrolledToBottom = true;
    _scrollToBottom();
    onMessagesChanged?.call();

    // 发送消息到服务器（通过WebSocket）
    try {
      signalingService.sendChatMessage(text);

      // 通过API发送消息以保存到数据库
      try {
        await meetingProvider.apiService.sendMessage(
          meetingId,
          SendMessageRequest(messageType: 'text', content: text),
        );

        // 发送成功，更新状态为已发送
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) {
          _messages[index] = _messages[index].copyWith(
            sendStatus: MessageSendStatus.sent,
          );
          onMessagesChanged?.call();
        }
      } catch (e) {
        // API发送失败，但WebSocket可能已发送，标记为已发送
        // 如果WebSocket也失败，会在下面catch中处理
        debugPrint('API发送消息失败，但WebSocket可能已发送: $e');
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) {
          _messages[index] = _messages[index].copyWith(
            sendStatus: MessageSendStatus.sent,
          );
          onMessagesChanged?.call();
        }
      }
    } catch (e, stackTrace) {
      // 发送失败，更新状态为失败
      debugPrint('发送消息失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      final index = _messages.indexWhere((m) => m.id == tempId);
      if (index != -1) {
        _messages[index] = _messages[index].copyWith(
          sendStatus: MessageSendStatus.failed,
        );
        onMessagesChanged?.call();

        if (context.mounted) {
          ErrorDisplay.showErrorWithAction(
            context,
            '消息发送失败',
            actionLabel: '重试',
            onAction: () {
              retryMessage(tempId);
            },
          );
        }
      }
    }
  }

  /// 重试发送消息
  Future<void> retryMessage(int messageId) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index == -1) return;

    final message = _messages[index];

    // 更新状态为发送中
    _messages[index] = message.copyWith(sendStatus: MessageSendStatus.sending);
    onMessagesChanged?.call();

    // 重新发送
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final signalingService = meetingProvider.signalingService;

    try {
      signalingService.sendChatMessage(message.content);

      try {
        await meetingProvider.apiService.sendMessage(
          meetingId,
          SendMessageRequest(messageType: message.messageType, content: message.content),
        );

        // 发送成功
        _messages[index] = message.copyWith(sendStatus: MessageSendStatus.sent);
        onMessagesChanged?.call();
      } catch (e) {
        debugPrint('重试发送消息失败: $e');
        _messages[index] = message.copyWith(sendStatus: MessageSendStatus.failed);
        onMessagesChanged?.call();
      }
    } catch (e) {
      debugPrint('重试发送消息失败: $e');
      _messages[index] = message.copyWith(sendStatus: MessageSendStatus.failed);
      onMessagesChanged?.call();
    }
  }

  /// 添加消息
  void addMessage(ChatMessage message, {bool showChat = false}) {
    _messages.add(message);
    // 如果聊天界面是关闭的，增加未读消息数量
    if (!showChat) {
      _unreadMessageCount++;
    }
    // 检查滚动位置后再决定是否滚动
    _checkScrollPosition();
    if (_isScrolledToBottom) {
      _scrollToBottom();
    }
    onMessagesChanged?.call();
  }

  /// 清除未读消息数量
  void clearUnreadCount() {
    _unreadMessageCount = 0;
    onMessagesChanged?.call();
  }

  /// 开始定期刷新消息
  void startPeriodicRefresh(MeetingProvider meetingProvider, bool showChat) {
    _stopMessagesRefresh = false;
    _loadMessagesPeriodically(meetingProvider, showChat);
  }

  /// 停止定期刷新消息
  void stopPeriodicRefresh() {
    _stopMessagesRefresh = true;
  }

  /// 定期加载消息
  void _loadMessagesPeriodically(MeetingProvider meetingProvider, bool showChat) {
    // 如果已停止刷新，不再继续
    if (_stopMessagesRefresh) {
      return;
    }

    // 每60秒加载一次消息，大幅减少频繁请求
    // 只在聊天区域显示时才刷新，减少不必要的请求
    Future.delayed(const Duration(seconds: 60), () {
      if (meetingProvider.isInMeeting && showChat && !_stopMessagesRefresh) {
        loadMessages();
        _loadMessagesPeriodically(meetingProvider, showChat);
      } else if (meetingProvider.isInMeeting && !_stopMessagesRefresh) {
        // 即使聊天区域未显示，也定期检查（间隔更长）
        Future.delayed(const Duration(seconds: 120), () {
          if (meetingProvider.isInMeeting && !_stopMessagesRefresh) {
            _loadMessagesPeriodically(meetingProvider, showChat);
          }
        });
      }
    });
  }

  /// 清理资源
  void dispose() {
    _stopMessagesRefresh = true;
    _scrollController.dispose();
  }
}

