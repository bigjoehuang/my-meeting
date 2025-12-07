import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../models/meeting.dart';
import '../../utils/error_handler_extensions.dart';

/// 控制栏组件
class ControlBar extends ConsumerStatefulWidget {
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
  ConsumerState<ControlBar> createState() => _ControlBarState();
}

class _ControlBarState extends ConsumerState<ControlBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    // 创建动画控制器（用于麦克风说话时的动效）
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    
    // 创建缩放动画（1.0 -> 1.2 -> 1.0）
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.2), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.2, end: 1.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meetingState = ref.watch(meetingNotifierProvider);
    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
    final authState = ref.watch(authNotifierProvider);
    final currentUserId = authState.currentUser?.id ?? 0;
    final isHost = widget.meeting.hostUserId == currentUserId;
    
    // 检查当前用户是否在说话
    final isCurrentUserSpeaking = meetingState.currentSpeaker == currentUserId;
    
    // 控制动画：如果当前用户在说话且未静音，启动动画
    if (isCurrentUserSpeaking && !meetingNotifier.isMuted) {
      if (!_animationController.isAnimating) {
        _animationController.repeat();
      }
    } else {
      if (_animationController.isAnimating) {
        _animationController.stop();
        _animationController.reset();
      }
    }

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
          // 麦克风按钮（带说话动效）
          ScaleTransition(
            scale: _scaleAnimation,
            child: IconButton(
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
              color: meetingNotifier.isMuted 
                  ? Colors.red 
                  : (isCurrentUserSpeaking ? Colors.green : Colors.blue),
            ),
          ),
          const Spacer(),
          if (isHost)
            ElevatedButton.icon(
              onPressed: widget.onEndMeeting,
              icon: const Icon(Icons.stop_circle),
              label: const Text('结束会议'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: widget.onLeaveMeeting,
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



