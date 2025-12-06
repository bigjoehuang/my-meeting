import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../models/meeting.dart';
import '../../utils/context_extensions.dart';
import '../../utils/error_handler_extensions.dart';

/// 控制栏组件
class ControlBar extends ConsumerWidget {
  final Meeting meeting;
  final VoidCallback onEndMeeting;
  final VoidCallback onLeaveMeeting;

  const ControlBar({
    super.key,
    required this.meeting,
    required this.onEndMeeting,
    required this.onLeaveMeeting,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meetingState = ref.watch(meetingNotifierProvider);
    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
    final authState = ref.watch(authNotifierProvider);
    final currentUserId = authState.currentUser?.id ?? 0;
    final isHost = meeting.hostUserId == currentUserId;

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
            icon: Icon(meetingNotifier.isMuted ? Icons.mic_off : Icons.mic),
            onPressed: () async {
              final wasMuted = meetingNotifier.isMuted;
              // 传递当前用户ID以检测是否被禁言
              final success = await meetingNotifier.toggleMute(currentUserId: currentUserId);
              if (context.mounted) {
                if (!success) {
                  // 被禁言时尝试开启麦克风被阻止
                  context.showWarning('您已被主持人禁言，无法开启麦克风');
                } else {
                  // 成功切换
                  if (wasMuted) {
                    context.showSuccess('麦克风已开启');
                  } else {
                    context.showWarning('麦克风已禁用');
                  }
                }
              }
            },
            color: meetingNotifier.isMuted ? Colors.red : Colors.blue,
          ),
          const Spacer(),
          if (isHost)
            ElevatedButton.icon(
              onPressed: onEndMeeting,
              icon: const Icon(Icons.stop_circle),
              label: const Text('结束会议'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: onLeaveMeeting,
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
  }
}



