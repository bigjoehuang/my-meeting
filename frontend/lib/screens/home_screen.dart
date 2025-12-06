import 'package:flutter/material.dart';
import '../providers/auth_provider.dart';
import '../providers/meeting_provider.dart';
import '../utils/provider_extensions.dart';
import '../utils/context_extensions.dart';
import 'create_meeting_screen.dart';
import 'join_meeting_screen.dart';
import 'meeting_screen.dart';
import 'settings_screen.dart';

/// 主页界面
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final meetingProvider = context.watch<MeetingProvider>();

    // 不再自动跳转到会议界面，允许用户在主界面选择返回会议

    return Scaffold(
      appBar: AppBar(
        title: const Text('会议应用'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
            tooltip: '设置',
          ),
          PopupMenuButton<String>(
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Row(
                  children: [
                    const Icon(Icons.person, size: 20),
                    const SizedBox(width: 8),
                    Text('用户: ${authProvider.currentUser?.username ?? ""}'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 20),
                    SizedBox(width: 8),
                    Text('退出登录'),
                  ],
                ),
              ),
            ],
            onSelected: (value) async {
              if (value == 'logout') {
                await authProvider.logout();
                if (context.canUse) {
                  context.safeCall(() {
                    Navigator.of(context).pushReplacementNamed('/login');
                  });
                }
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.video_call,
                    size: 80,
                    color: Colors.blue,
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    '欢迎使用会议应用',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 32),

                  // 如果正在会议中，显示返回会议按钮
                  if (meetingProvider.isInMeeting && meetingProvider.currentMeeting != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => MeetingScreen(meeting: meetingProvider.currentMeeting!),
                            ),
                          );
                        },
                        icon: const Icon(Icons.video_call, size: 20),
                        label: Text(
                          '返回会议: ${meetingProvider.currentMeeting!.title}',
                          style: const TextStyle(fontSize: 16),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),
                  ],

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: meetingProvider.isInMeeting
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const CreateMeetingScreen()),
                              );
                            },
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                      label: const Text('创建会议', style: TextStyle(fontSize: 16)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: meetingProvider.isInMeeting
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const JoinMeetingScreen()),
                              );
                            },
                      icon: const Icon(Icons.login, size: 20),
                      label: const Text('加入会议', style: TextStyle(fontSize: 16)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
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

