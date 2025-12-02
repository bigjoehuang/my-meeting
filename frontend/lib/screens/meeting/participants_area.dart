import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/meeting.dart';
import '../../providers/auth_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/signal_strength_widget.dart';
import '../../screens/meeting/meeting_screen_utils.dart';

/// 参与者列表区域组件
class ParticipantsArea extends StatelessWidget {
  final List<Participant> participants;
  final int? currentSpeakerId;
  final Meeting meeting;
  final MeetingProvider meetingProvider;

  const ParticipantsArea({
    super.key,
    required this.participants,
    this.currentSpeakerId,
    required this.meeting,
    required this.meetingProvider,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey[100],
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue,
            child: Row(
              children: [
                const Icon(Icons.people, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  '参与者 (${participants.length})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: participants.isEmpty
                ? const Center(
                    child: Text(
                      '暂无参与者',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: participants.length,
                    itemBuilder: (context, index) {
                      final participant = participants[index];
                      final isSpeaking = currentSpeakerId == participant.userId;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        color: isSpeaking ? Colors.green[50] : null,
                        elevation: isSpeaking ? 4 : 1,
                        child: ListTile(
                          leading: AvatarWidget(
                            avatarUrl: participant.avatarUrl,
                            nickname: participant.nickname,
                            username: participant.username,
                            userId: participant.userId,
                            radius: 20,
                            showOnlineStatus: true,
                            isOnline: participant.isOnline,
                          ),
                          title: Row(
                            children: [
                              if (isSpeaking) ...[
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: const BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox(),
                                ),
                              ],
                              Flexible(
                                child: Text(
                                  participant.nickname.isNotEmpty
                                      ? participant.nickname
                                      : participant.username.isNotEmpty
                                          ? participant.username
                                          : '用户 ${participant.userId}',
                                  style: TextStyle(
                                    fontWeight: isSpeaking ? FontWeight.bold : FontWeight.normal,
                                    color: isSpeaking ? Colors.green[700] : null,
                                  ),
                                ),
                              ),
                              if (participant.isHost) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.orange,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    '主持人',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            participant.username.isNotEmpty
                                ? '@${participant.username}'
                                : '用户ID: ${participant.userId}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Builder(
                                builder: (context) {
                                  final authProvider = Provider.of<AuthProvider>(context, listen: false);
                                  final currentUserId = authProvider.currentUser?.id;
                                  final currentHostUserId = meetingProvider.currentMeeting?.hostUserId ?? meeting.hostUserId;
                                  final isHost = currentHostUserId == currentUserId;
                                  final isSelf = participant.userId == currentUserId;
                                  
                                  // 自己可见自己的信号强度，主持人可见所有人的信号强度
                                  if (isSelf || isHost) {
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: SignalStrengthWidget(
                                        signalStrength: participant.signalStrength,
                                        size: 16,
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                              Icon(
                                participant.isMuted ? Icons.mic_off : Icons.mic,
                                size: 16,
                                color: participant.isMuted ? Colors.red : Colors.green,
                              ),
                              const SizedBox(width: 8),
                              // 主持人可以控制其他人的麦克风和移除参会者
                              Builder(
                                builder: (context) {
                                  final authProvider = Provider.of<AuthProvider>(context, listen: false);
                                  final currentUserId = authProvider.currentUser?.id;
                                  final currentHostUserId = meetingProvider.currentMeeting?.hostUserId ?? meeting.hostUserId;
                                  final isCurrentHost = currentHostUserId == currentUserId;
                                  
                                  if (isCurrentHost && !participant.isHost) {
                                    return Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            participant.isMuted ? Icons.volume_up : Icons.volume_off,
                                            size: 18,
                                            color: participant.isMuted ? Colors.green : Colors.orange,
                                          ),
                                          onPressed: () async {
                                            final success = await meetingProvider.controlParticipantMute(
                                              participant.userId,
                                              !participant.isMuted,
                                            );
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text(success
                                                      ? (participant.isMuted ? '已允许 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username} 说话' : '已禁言 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username}')
                                                      : '操作失败'),
                                                  duration: const Duration(seconds: 2),
                                                  backgroundColor: success ? Colors.green : Colors.red,
                                                ),
                                              );
                                            }
                                          },
                                          tooltip: participant.isMuted ? '允许说话' : '禁言',
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.swap_horiz,
                                            size: 18,
                                            color: Colors.blue,
                                          ),
                                          onPressed: () async {
                                            final confirmed = await showDialog<bool>(
                                              context: context,
                                              builder: (dialogContext) => AlertDialog(
                                                title: const Text('转交主持人'),
                                                content: Text('确定要将主持人身份转交给 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username} 吗？\n\n转交后，您将失去主持人权限。'),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () => Navigator.of(dialogContext).pop(false),
                                                    child: const Text('取消'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () => Navigator.of(dialogContext).pop(true),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor: Colors.blue,
                                                    ),
                                                    child: const Text('确认转交'),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (confirmed == true && context.mounted) {
                                              final success = await meetingProvider.transferHost(participant.userId);
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(success
                                                        ? '主持人身份已转交给 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username}'
                                                        : '转交失败'),
                                                    duration: const Duration(seconds: 3),
                                                    backgroundColor: success ? Colors.green : Colors.red,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          tooltip: '转交主持人',
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.person_remove,
                                            size: 18,
                                            color: Colors.red,
                                          ),
                                          onPressed: () async {
                                            final confirmed = await showDialog<bool>(
                                              context: context,
                                              builder: (dialogContext) => AlertDialog(
                                                title: const Text('确认移除'),
                                                content: Text('确定要移除 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username} 吗？'),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () => Navigator.of(dialogContext).pop(false),
                                                    child: const Text('取消'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () => Navigator.of(dialogContext).pop(true),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor: Colors.red,
                                                    ),
                                                    child: const Text('移除'),
                                                  ),
                                                ],
                                              ),
                                            );
                                            
                                            if (confirmed == true && context.mounted) {
                                              final success = await meetingProvider.removeParticipant(participant.userId);
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(success
                                                        ? '已移除 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username}'
                                                        : meetingProvider.error ?? '移除失败'),
                                                    duration: const Duration(seconds: 2),
                                                    backgroundColor: success ? Colors.green : Colors.red,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          tooltip: '移除参会者',
                                        ),
                                      ],
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                              const SizedBox(width: 4),
                              Text(
                                MeetingScreenUtils.formatTime(participant.joinedAt),
                                style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

