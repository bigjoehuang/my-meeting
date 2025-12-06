import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/meeting.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../utils/error_handler_extensions.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/signal_strength_widget.dart';
import '../../widgets/confirm_dialog.dart';
import '../../screens/meeting/meeting_screen_utils.dart';

/// 参与者列表区域组件
class ParticipantsArea extends ConsumerStatefulWidget {
  final List<Participant> participants;
  final int? currentSpeakerId;
  final Meeting meeting;
  final MeetingNotifier meetingNotifier;

  const ParticipantsArea({
    super.key,
    required this.participants,
    this.currentSpeakerId,
    required this.meeting,
    required this.meetingNotifier,
  });

  @override
  ConsumerState<ParticipantsArea> createState() => _ParticipantsAreaState();
}

class _ParticipantsAreaState extends ConsumerState<ParticipantsArea> {
  int? _selectedParticipantId;

  @override
  Widget build(BuildContext context) {
    // 使用 select 精确监听需要的状态，减少不必要的重建
    final currentUserId = ref.watch(
      authNotifierProvider.select((state) => state.currentUser?.id),
    );
    final currentMeeting = ref.watch(
      meetingNotifierProvider.select((state) => state.currentMeeting),
    );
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
                  '参与者 (${widget.participants.length})',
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
            child: widget.participants.isEmpty
                ? const Center(
                    child: Text(
                      '暂无参与者',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: widget.participants.length,
                    itemBuilder: (context, index) {
                      final participant = widget.participants[index];
                      final isSpeaking = widget.currentSpeakerId == participant.userId;
                      final isSelected = _selectedParticipantId == participant.userId;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        color: isSpeaking 
                            ? Colors.green[50] 
                            : (isSelected ? Colors.blue[50] : null),
                        elevation: isSpeaking ? 4 : (isSelected ? 2 : 1),
                        child: ListTile(
                          onTap: () {
                            // 点击切换选中状态
                            setState(() {
                              if (_selectedParticipantId == participant.userId) {
                                _selectedParticipantId = null; // 取消选中
                              } else {
                                _selectedParticipantId = participant.userId; // 选中
                              }
                            });
                          },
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
                              // 主持人操作按钮，只在选中时显示
                              if (isSelected) ...[
                                Builder(
                                  builder: (context) {
                                    final currentHostUserId = currentMeeting?.hostUserId ?? widget.meeting.hostUserId;
                                    final isCurrentHost = currentHostUserId == currentUserId;
                                    
                                    if (isCurrentHost && !participant.isHost) {
                                      return Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox(width: 8),
                                          IconButton(
                                            icon: Icon(
                                              participant.isMuted ? Icons.volume_up : Icons.volume_off,
                                              size: 18,
                                              color: participant.isMuted ? Colors.green : Colors.orange,
                                            ),
                                            onPressed: () async {
                                              final participantName = participant.nickname.isNotEmpty
                                                  ? participant.nickname
                                                  : participant.username;
                                              
                                              // 显示确认对话框
                                              final confirmed = participant.isMuted
                                                  ? await ConfirmDialog.showUnmuteParticipant(
                                                      context: context,
                                                      participantName: participantName,
                                                    )
                                                  : await ConfirmDialog.showMuteParticipant(
                                                      context: context,
                                                      participantName: participantName,
                                                    );
                                              
                                              if (!context.mounted) return;
                                              
                                              if (confirmed == true) {
                                                final success = await widget.meetingNotifier.controlParticipantMute(
                                                  participant.userId,
                                                  !participant.isMuted,
                                                );
                                                if (!context.mounted) return;
                                                
                                                if (success) {
                                                  context.showSuccess(
                                                    participant.isMuted
                                                        ? '已允许 $participantName 说话'
                                                        : '已禁言 $participantName',
                                                  );
                                                } else {
                                                  context.showError('操作失败');
                                                }
                                              }
                                            },
                                            tooltip: participant.isMuted ? '允许说话' : '禁言',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.swap_horiz,
                                              size: 18,
                                              color: Colors.blue,
                                            ),
                                            onPressed: () async {
                                              final confirmed = await ConfirmDialog.showTransferHost(
                                                context: context,
                                                participantName: participant.nickname.isNotEmpty
                                                    ? participant.nickname
                                                    : participant.username,
                                              );
                                              if (confirmed == true && context.mounted) {
                                                final success = await widget.meetingNotifier.transferHost(participant.userId);
                                                if (context.mounted) {
                                                  if (success) {
                                                    context.showSuccess(
                                                      '主持人身份已转交给 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username}',
                                                    );
                                                    // 转交后取消选中
                                                    setState(() {
                                                      _selectedParticipantId = null;
                                                    });
                                                  } else {
                                                    context.showError('转交失败');
                                                  }
                                                }
                                              }
                                            },
                                            tooltip: '转交主持人',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.person_remove,
                                              size: 18,
                                              color: Colors.red,
                                            ),
                                            onPressed: () async {
                                              final confirmed = await ConfirmDialog.showRemoveParticipant(
                                                context: context,
                                                participantName: participant.nickname.isNotEmpty
                                                    ? participant.nickname
                                                    : participant.username,
                                              );
                                              
                                              if (confirmed == true && context.mounted) {
                                                final success = await widget.meetingNotifier.removeParticipant(participant.userId);
                                                if (context.mounted) {
                                                  if (success) {
                                                    context.showSuccess(
                                                      '已移除 ${participant.nickname.isNotEmpty ? participant.nickname : participant.username}',
                                                    );
                                                    // 移除后取消选中
                                                    setState(() {
                                                      _selectedParticipantId = null;
                                                    });
                                                  } else {
                                                    final errorState = ref.read(meetingNotifierProvider);
                                                    context.showError(
                                                      errorState.error,
                                                      defaultMessage: '移除失败',
                                                    );
                                                  }
                                                }
                                              }
                                            },
                                            tooltip: '移除参会者',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                          ),
                                        ],
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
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
                                  final currentHostUserId = currentMeeting?.hostUserId ?? widget.meeting.hostUserId;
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

