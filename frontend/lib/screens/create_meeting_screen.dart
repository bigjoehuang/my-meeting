import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';
import '../utils/context_extensions.dart';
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
  final _descriptionController = TextEditingController();
  int _maxParticipants = 100;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateMeeting() async {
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
    if (existingMeeting != null && context.canUse) {
      // 显示确认对话框
      final confirmed = await ConfirmDialog.showLeaveCurrentMeeting(
        context: context,
        currentMeetingTitle: existingMeeting.title,
        action: '创建新会议',
      );

      if (confirmed != true || !context.canUse) {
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

    final success = await meetingNotifier.createAndJoinMeeting(
      _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      maxParticipants: _maxParticipants,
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
    final meetingState = ref.watch(meetingNotifierProvider);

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
                      return '标题';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: '描述（可选）',
                    prefixIcon: Icon(Icons.description),
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),

                const SizedBox(height: 16),

                DropdownButtonFormField<int>(
                  value: _maxParticipants,
                  decoration: const InputDecoration(
                    labelText: '最大参与人数',
                    prefixIcon: Icon(Icons.people),
                    border: OutlineInputBorder(),
                  ),
                  items: [10, 20, 50, 100, 200, 500]
                      .map((value) => DropdownMenuItem(
                            value: value,
                            child: Text('$value 人'),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _maxParticipants = value;
                      });
                    }
                  },
                ),

                const SizedBox(height: 32),

                ElevatedButton(
                  onPressed: meetingState.isLoading ? null : _handleCreateMeeting,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: meetingState.isLoading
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

