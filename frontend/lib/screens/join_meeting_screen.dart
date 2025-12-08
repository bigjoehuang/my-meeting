import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';
import '../utils/context_extensions.dart';
import '../utils/error_handler_extensions.dart';
import '../widgets/confirm_dialog.dart';
import 'meeting_screen.dart';

/// 加入会议界面
class JoinMeetingScreen extends ConsumerStatefulWidget {
  const JoinMeetingScreen({super.key});

  @override
  ConsumerState<JoinMeetingScreen> createState() => _JoinMeetingScreenState();
}

class _JoinMeetingScreenState extends ConsumerState<JoinMeetingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _inviteCodeController = TextEditingController();

  @override
  void dispose() {
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _handleJoinMeeting() async {
    debugPrint('_handleJoinMeeting [用户操作] 点击加入会议按钮');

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
        action: '加入新会议',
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

    final success = await meetingNotifier.joinMeeting(
      _inviteCodeController.text.trim(),
    );

    if (!mounted) return;

    final meetingState = ref.read(meetingNotifierProvider);
    if (success && meetingState.currentMeeting != null) {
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
          defaultMessage: '加入会议失败',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 只监听 isLoading 状态，避免不必要的重建
    final isLoading = ref.watch(
      meetingNotifierProvider.select((state) => state.isLoading),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('加入会议'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.login,
                    size: 80,
                    color: Colors.blue,
                  ),

                  const SizedBox(height: 32),

                  const Text(
                    '加入会议',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 32),

                  // 使用 RepaintBoundary 隔离输入框，避免不必要的重绘
                  RepaintBoundary(
                    child: TextFormField(
                      controller: _inviteCodeController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: '邀请码',
                        prefixIcon: Icon(Icons.vpn_key),
                        border: OutlineInputBorder(),
                        hintText: '请输入邀请码',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return '请输入邀请码';
                        }
                        if (!RegExp(r'^\d+$').hasMatch(value)) {
                          return '邀请码只能包含数字';
                        }
                        return null;
                      },
                    ),
                  ),

                  const SizedBox(height: 32),

                  ElevatedButton(
                    onPressed: isLoading ? null : _handleJoinMeeting,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('加入会议', style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

