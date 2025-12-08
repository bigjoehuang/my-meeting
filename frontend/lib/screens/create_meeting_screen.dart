import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';
import '../utils/error_handler_extensions.dart';
import '../widgets/confirm_dialog.dart';
import 'meeting_screen.dart';

/// 创建会议界面
class CreateMeetingScreen extends ConsumerStatefulWidget {
  const CreateMeetingScreen({super.key});

  @override
  ConsumerState<CreateMeetingScreen> createState() => _CreateMeetingScreenState();
}

class _CreateMeetingScreenState extends ConsumerState<CreateMeetingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateMeeting() async {
    debugPrint('_handleCreateMeeting [用户操作] 点击创建会议按钮');

    if (!_formKey.currentState!.validate()) {
      return;
    }

    // 检查用户是否已登录
    final authState = ref.read(authNotifierProvider);
    if (!authState.isLoggedIn) {
      if (mounted) {
        context.showError('请先登录');
        Navigator.of(context).pushReplacementNamed('/login');
      }
      return;
    }

    final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
    
    // 检查用户是否已在其他会议中
    final existingMeeting = await meetingNotifier.apiService.getUserActiveMeeting();
    if (existingMeeting != null) {
      if (!mounted) return;
      
      // 判断用户是否是主持人
      // 优先使用后端返回的 isHost 字段，如果没有则通过 hostUserId 判断
      final authState = ref.read(authNotifierProvider);
      final currentUserId = authState.currentUser?.id;
      final isHost = existingMeeting.isHost ?? 
                     (currentUserId != null && existingMeeting.hostUserId == currentUserId);

      if (isHost) {
        // 用户是主持人，提示确认结束会议
        final confirmed = await ConfirmDialog.showEndMeetingAndCreateNew(
          context: context,
          currentMeetingTitle: existingMeeting.title,
        );

        if (!mounted) return;
        if (confirmed != true) {
          return; // 用户取消
        }

        // 用户确认结束会议，先结束之前的会议
        try {
          await meetingNotifier.apiService.endMeeting(existingMeeting.id);
        } catch (e) {
          if (mounted) {
            context.showError(e, defaultMessage: '结束之前的会议失败');
          }
          return;
        }
      } else {
        // 用户不是主持人，提示离开会议
        final confirmed = await ConfirmDialog.showLeaveCurrentMeeting(
          context: context,
          currentMeetingTitle: existingMeeting.title,
          action: '创建新会议',
        );

        if (!mounted) return;
        if (confirmed != true) {
          return; // 用户取消
        }

        // 用户确认离开，先离开之前的会议
        try {
          await meetingNotifier.apiService.leaveMeeting(existingMeeting.id);
        } catch (e) {
          if (mounted) {
            context.showError(e, defaultMessage: '离开之前的会议失败');
          }
          return;
        }
      }
    }

    final success = await meetingNotifier.createAndJoinMeeting(
      _titleController.text.trim(),
    );

    if (!mounted) return;

    final meetingState = ref.read(meetingNotifierProvider);
    if (success && meetingState.currentMeeting != null) {
      // 进入会议界面
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => MeetingScreen(meeting: meetingState.currentMeeting!),
          ),
        );
      }
    } else {
      if (mounted) {
        context.showError(
          meetingState.error,
          defaultMessage: '创建会议失败',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 只监听 isLoading 状态，避免不必要的重建导致输入框丢失焦点
    final isLoading = ref.watch(
      meetingNotifierProvider.select((state) => state.isLoading),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('创建会议'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.add_circle_outline,
                  size: 80,
                  color: Colors.blue,
                ),

                const SizedBox(height: 32),

                const Text(
                  '创建新会议',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 32),

                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: '标题',
                    prefixIcon: Icon(Icons.title),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return '标题不能为空';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 32),

                ElevatedButton(
                  onPressed: isLoading ? null : _handleCreateMeeting,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('创建会议', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

