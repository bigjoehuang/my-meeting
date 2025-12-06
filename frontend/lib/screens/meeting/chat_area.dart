import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/message.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/emoji_picker_widget.dart';

/// 聊天区域组件
class ChatArea extends ConsumerStatefulWidget {
  final List<ChatMessage> messages;
  final ScrollController scrollController;
  final bool hasMoreMessages;
  final bool isLoadingMessages;
  final VoidCallback onLoadMore;
  final Function(String) onSendMessage;
  final Function(int) onRetryMessage;
  final int unreadCount;
  final bool showChat;

  const ChatArea({
    super.key,
    required this.messages,
    required this.scrollController,
    required this.hasMoreMessages,
    required this.isLoadingMessages,
    required this.onLoadMore,
    required this.onSendMessage,
    required this.onRetryMessage,
    required this.unreadCount,
    required this.showChat,
  });

  @override
  ConsumerState<ChatArea> createState() => _ChatAreaState();
}

class _ChatAreaState extends ConsumerState<ChatArea> {
  final TextEditingController _messageController = TextEditingController();
  bool _showEmojiPicker = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildSendStatusIcon(MessageSendStatus status) {
    switch (status) {
      case MessageSendStatus.sending:
        return const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
          ),
        );
      case MessageSendStatus.sent:
        return const Icon(
          Icons.check,
          size: 12,
          color: Colors.white70,
        );
      case MessageSendStatus.failed:
        return const Icon(
          Icons.error_outline,
          size: 12,
          color: Colors.red,
        );
    }
  }

  void _handleSendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    
    widget.onSendMessage(text);
    _messageController.clear();
    setState(() {
      _showEmojiPicker = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey[100],
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue,
            child: const Row(
              children: [
                Icon(Icons.chat, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  '聊天',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: widget.scrollController,
              padding: const EdgeInsets.all(8),
              reverse: false,
              itemCount: widget.messages.length + (widget.hasMoreMessages ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0 && widget.hasMoreMessages) {
                  return Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Center(
                      child: widget.isLoadingMessages
                          ? const CircularProgressIndicator()
                          : TextButton(
                              onPressed: widget.onLoadMore,
                              child: const Text('加载更多历史消息'),
                            ),
                    ),
                  );
                }

                final messageIndex = widget.hasMoreMessages ? index - 1 : index;
                if (messageIndex < 0 || messageIndex >= widget.messages.length) {
                  return const SizedBox.shrink();
                }

                final message = widget.messages[messageIndex];
                final isSystemMessage = message.messageType == 'system';

                if (isSystemMessage) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            message.content,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[700],
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                // 使用 select 精确监听当前用户ID，减少不必要的重建
                final currentUserId = ref.watch(
                  authNotifierProvider.select((state) => state.currentUser?.id),
                ) ?? 0;
                final isMyMessage = message.senderUserId == currentUserId;

                if (isMyMessage) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onLongPress: message.sendStatus == MessageSendStatus.failed
                                ? () => widget.onRetryMessage(message.id)
                                : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.green[400],
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    message.content,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _formatTime(message.sentAt),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.white.withValues(alpha: 0.7),
                                        ),
                                      ),
                                      if (message.sendStatus != null) ...[
                                        const SizedBox(width: 4),
                                        _buildSendStatusIcon(message.sendStatus!),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 使用 select 精确监听用户信息，减少不必要的重建
                        Consumer(
                          builder: (context, ref, child) {
                            final currentUser = ref.watch(
                              authNotifierProvider.select((state) => state.currentUser),
                            );
                            return AvatarWidget(
                              avatarUrl: currentUser?.avatarUrl,
                              nickname: currentUser?.nickname,
                              username: currentUser?.username,
                              userId: currentUser?.id,
                              radius: 16,
                            );
                          },
                        ),
                      ],
                    ),
                  );
                } else {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AvatarWidget(
                          avatarUrl: null,
                          nickname: null,
                          username: null,
                          userId: message.senderUserId,
                          radius: 16,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[300]!),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '用户 ${message.senderUserId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  message.content,
                                  style: const TextStyle(
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatTime(message.sentAt),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
              },
            ),
          ),
          if (_showEmojiPicker)
            EmojiPickerWidget(
              onEmojiSelected: (emoji) {
                final text = _messageController.text;
                final selection = _messageController.selection;
                final newText = text.replaceRange(
                  selection.start,
                  selection.end,
                  emoji,
                );
                _messageController.value = TextEditingValue(
                  text: newText,
                  selection: TextSelection.collapsed(
                    offset: selection.start + emoji.length,
                  ),
                );
              },
            ),
          Container(
            padding: const EdgeInsets.all(8),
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
              children: [
                IconButton(
                  icon: Icon(
                    _showEmojiPicker ? Icons.keyboard : Icons.emoji_emotions,
                    color: _showEmojiPicker ? Colors.blue : Colors.grey,
                  ),
                  onPressed: () {
                    setState(() {
                      _showEmojiPicker = !_showEmojiPicker;
                    });
                  },
                  tooltip: _showEmojiPicker ? '隐藏表情' : '显示表情',
                ),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: const InputDecoration(
                      hintText: '输入消息...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: (_) => _handleSendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: _handleSendMessage,
                  color: Colors.blue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

