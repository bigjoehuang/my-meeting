import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/meeting_provider.dart';
import '../providers/auth_provider.dart';
import 'meeting_screen.dart';

/// 创建会议界面
class CreateMeetingScreen extends StatefulWidget {
  const CreateMeetingScreen({super.key});

  @override
  State<CreateMeetingScreen> createState() => _CreateMeetingScreenState();
}

class _CreateMeetingScreenState extends State<CreateMeetingScreen> {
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
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isLoggedIn) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('请先登录'),
            backgroundColor: Colors.red,
          ),
        );
        Navigator.of(context).pushReplacementNamed('/login');
      }
      return;
    }

    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    
    // 检查用户是否已在其他会议中
    final existingMeeting = await meetingProvider.apiService.getUserActiveMeeting();
    if (existingMeeting != null && mounted && context.mounted) {
      // 显示确认对话框
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认离开会议'),
          content: Text('您当前正在会议"${existingMeeting.title}"中。\n\n创建新会议将离开当前会议，是否继续？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确认离开', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted || !context.mounted) {
        return; // 用户取消
      }

      // 用户确认离开，先离开之前的会议
      try {
        await meetingProvider.apiService.leaveMeeting(existingMeeting.id);
      } catch (e) {
        if (mounted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('离开之前的会议失败: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
    }

    final success = await meetingProvider.createAndJoinMeeting(
      _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      maxParticipants: _maxParticipants,
    );

    if (success && meetingProvider.currentMeeting != null && mounted && context.mounted) {
      // 直接进入会议
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MeetingScreen(meeting: meetingProvider.currentMeeting!),
        ),
      );
    } else if (mounted && context.mounted) {
      // 显示详细错误信息
      final error = meetingProvider.error ?? '创建会议失败';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: '查看详情',
            textColor: Colors.white,
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('错误详情'),
                  content: SingleChildScrollView(
                    child: SelectableText(
                      error,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  actions: [
                    TextButton.icon(
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('复制'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: error));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('错误信息已复制到剪贴板'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final meetingProvider = Provider.of<MeetingProvider>(context);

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
                  onPressed: meetingProvider.isLoading ? null : _handleCreateMeeting,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: meetingProvider.isLoading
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

