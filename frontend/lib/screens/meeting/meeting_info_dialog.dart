import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/meeting.dart';
import '../../providers/meeting_provider.dart';

/// 会议信息对话框组件
class MeetingInfoDialog extends StatelessWidget {
  final Meeting meeting;
  final MeetingProvider meetingProvider;

  const MeetingInfoDialog({
    super.key,
    required this.meeting,
    required this.meetingProvider,
  });

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildInfoRow(BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    String? helpText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: Colors.grey[700]),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
              ),
            ),
            if (helpText != null) ...[
              const SizedBox(width: 8),
              Icon(Icons.help_outline, size: 14, color: Colors.grey[500]),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.copy, size: 20),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('已复制 $label'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _shareInvitation(BuildContext context, String inviteCode) async {
    try {
      final meetingTitle = meeting.title;
      final shareText = '邀请您加入会议：$meetingTitle\n\n邀请码：$inviteCode\n\n请在应用中输入邀请码加入会议。';
      await Share.share(shareText, subject: '会议邀请');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('分享失败，请稍后重试'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final invitation = meetingProvider.currentInvitation;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.info_outline, color: Colors.blue),
          SizedBox(width: 8),
          Text('会议详情'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (invitation != null) ...[
              _buildInfoRow(
                context,
                label: '邀请码',
                value: invitation.inviteCode,
                icon: Icons.vpn_key,
              ),
              const SizedBox(height: 8),
              Text(
                '有效期至: ${_formatDateTime(invitation.expiresAt)}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
              Text(
                '使用次数: ${invitation.currentUses}/${invitation.maxUses}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ] else ...[
              const Text(
                '邀请码生成中...',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () async {
                  await meetingProvider.createInvitation();
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    showDialog(
                      context: context,
                      builder: (ctx) => MeetingInfoDialog(
                        meeting: meeting,
                        meetingProvider: meetingProvider,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('生成邀请码'),
              ),
            ],
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            Text(
              '提示：将邀请码分享给其他人，他们只需要输入邀请码即可加入会议。',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (invitation != null)
          TextButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('分享'),
            onPressed: () => _shareInvitation(context, invitation.inviteCode),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}



