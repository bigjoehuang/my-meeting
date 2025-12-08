import 'package:flutter/material.dart';

/// AppBar（独立的 Widget，避免频繁重建）
class MeetingAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String meetingTitle;
  final String? startTimeText;
  final bool showParticipants;
  final bool showChat;
  final int unreadMessageCount;
  final VoidCallback onToggleParticipants;
  final VoidCallback onToggleChat;
  final VoidCallback onShowInfo;

  const MeetingAppBar({
    super.key,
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
          onPressed: onShowInfo,
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              icon: Icon(showChat ? Icons.chat_bubble : Icons.chat_bubble_outline),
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








