import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/meeting.dart';

/// 控制栏组件
class ControlBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Consumer<MeetingProvider>(
      builder: (context, provider, child) {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        final currentUserId = authProvider.currentUser?.id ?? 0;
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
                icon: Icon(provider.isMuted ? Icons.mic_off : Icons.mic),
                onPressed: () async {
                  final wasMuted = provider.isMuted;
                  // 传递当前用户ID以检测是否被禁言
                  final success = await provider.toggleMute(currentUserId: currentUserId);
                  if (context.mounted) {
                    if (!success) {
                      // 被禁言时尝试开启麦克风被阻止
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('您已被主持人禁言，无法开启麦克风'),
                          duration: Duration(seconds: 2),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    } else {
                      // 成功切换
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(wasMuted ? '麦克风已开启' : '麦克风已禁用'),
                          duration: const Duration(seconds: 1),
                          backgroundColor: wasMuted ? Colors.green : Colors.orange,
                        ),
                      );
                    }
                  }
                },
                color: provider.isMuted ? Colors.red : Colors.blue,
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
      },
    );
  }
}



