import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/meeting_provider.dart';
import 'meeting_screen.dart';

/// 加入会议界面
class JoinMeetingScreen extends StatefulWidget {
  const JoinMeetingScreen({super.key});

  @override
  State<JoinMeetingScreen> createState() => _JoinMeetingScreenState();
}

class _JoinMeetingScreenState extends State<JoinMeetingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _meetingIdController = TextEditingController();
  final _inviteCodeController = TextEditingController();

  @override
  void dispose() {
    _meetingIdController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _handleJoinMeeting() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final meetingId = int.tryParse(_meetingIdController.text.trim());
    
    if (meetingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请输入有效的会议ID'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final success = await meetingProvider.joinMeeting(
      meetingId,
      _inviteCodeController.text.trim(),
    );

    if (success && meetingProvider.currentMeeting != null && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MeetingScreen(meeting: meetingProvider.currentMeeting!),
        ),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(meetingProvider.error ?? '加入会议失败'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final meetingProvider = Provider.of<MeetingProvider>(context);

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
                  TextFormField(
                    controller: _meetingIdController,
                    decoration: const InputDecoration(
                      labelText: '会议ID',
                      prefixIcon: Icon(Icons.numbers),
                      border: OutlineInputBorder(),
                      hintText: '请输入会议ID（数字）',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return '请输入会议ID';
                      }
                      if (int.tryParse(value) == null) {
                        return '请输入有效的数字ID';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _inviteCodeController,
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
                      return null;
                    },
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: meetingProvider.isLoading ? null : _handleJoinMeeting,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: meetingProvider.isLoading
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

