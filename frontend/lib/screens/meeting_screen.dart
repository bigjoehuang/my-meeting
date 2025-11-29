import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../models/meeting.dart';
import '../providers/meeting_provider.dart';
import '../services/signaling_service.dart';
import '../models/message.dart';

/// 会议界面（包含视频和聊天）
class MeetingScreen extends StatefulWidget {
  final Meeting meeting;

  const MeetingScreen({super.key, required this.meeting});

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final List<RTCVideoRenderer> _remoteRenderers = [];
  final List<ChatMessage> _messages = [];
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _messageScrollController = ScrollController();
  bool _showChat = false;
  bool _showParticipants = false;

  @override
  void initState() {
    super.initState();
    _initRenderers();
    _setupListeners();
    _loadMessages();
    _loadParticipants();
  }

  Future<void> _loadParticipants() async {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    await meetingProvider.loadParticipants();
    // 只在参与者区域显示时才开始定期刷新
    if (_showParticipants) {
      meetingProvider.startParticipantsRefresh(shouldRefresh: true);
    }
  }

  Future<void> _initRenderers() async {
    await _localRenderer.initialize();
    setState(() {});
  }

  void _setupListeners() {
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final webrtcService = meetingProvider.webrtcService;
    final signalingService = meetingProvider.signalingService;

    // 监听本地流
    webrtcService.localStreamStream.listen((stream) {
      if (mounted) {
        if (stream != null) {
          _localRenderer.srcObject = stream;
        }
        setState(() {
          // 更新状态以刷新视频区域
        });
      }
    });

    // 监听远程流
    webrtcService.remoteStreamsStream.listen((streams) async {
      // 先清理旧的渲染器
      for (var renderer in _remoteRenderers) {
        await renderer.dispose();
      }
      
      final newRenderers = <RTCVideoRenderer>[];
      for (var stream in streams) {
        final renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = stream;
        newRenderers.add(renderer);
      }
      
      if (mounted) {
        setState(() {
          _remoteRenderers.clear();
          _remoteRenderers.addAll(newRenderers);
        });
      }
    });

    // 监听聊天消息和系统消息
    signalingService.messageStream.listen((message) {
      if (message.type == SignalingMessageType.chat) {
        setState(() {
          _messages.add(ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch,
            meetingId: widget.meeting.id,
            senderUserId: int.tryParse(message.from) ?? 0,
            messageType: message.data['message_type'] ?? 'text',
            content: message.data['content'] ?? '',
            sentAt: DateTime.now(),
          ));
        });
        _scrollToBottom();
      }
    });
    
    // 定期加载消息（包括系统消息）
    _loadMessagesPeriodically(meetingProvider);
  }

  Future<void> _loadMessages() async {
    // 加载历史消息（包括系统消息）
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    try {
      final messages = await meetingProvider.apiService.getMessages(widget.meeting.id);
      if (mounted) {
        setState(() {
          _messages.clear();
          _messages.addAll(messages);
        });
        _scrollToBottom();
      }
    } catch (e) {
      print('加载消息失败: $e');
      print('会议ID: ${widget.meeting.id}');
    }
  }
  
  void _loadMessagesPeriodically(MeetingProvider meetingProvider) {
    // 每10秒加载一次消息，确保系统消息能及时显示
    // 只在聊天区域显示时才刷新，减少不必要的请求
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted && meetingProvider.isInMeeting && _showChat) {
        _loadMessages();
        _loadMessagesPeriodically(meetingProvider);
      } else if (mounted && meetingProvider.isInMeeting) {
        // 即使聊天区域未显示，也定期检查（间隔更长）
        Future.delayed(const Duration(seconds: 20), () {
          if (mounted && meetingProvider.isInMeeting) {
            _loadMessagesPeriodically(meetingProvider);
          }
        });
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_messageScrollController.hasClients) {
        _messageScrollController.animateTo(
          _messageScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    final signalingService = meetingProvider.signalingService;

    signalingService.sendChatMessage(text);
    _messageController.clear();
  }

  Future<void> _leaveMeeting() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('离开会议'),
        content: const Text('确定要离开会议吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('离开'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
      await meetingProvider.leaveMeeting();

      // 清理渲染器
      await _localRenderer.dispose();
      for (var renderer in _remoteRenderers) {
        await renderer.dispose();
      }

      // 检查 context 是否仍然有效
      if (mounted && context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    // 停止所有刷新
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
    meetingProvider.stopParticipantsRefresh();
    
    _localRenderer.dispose();
    for (var renderer in _remoteRenderers) {
      renderer.dispose();
    }
    _messageController.dispose();
    _messageScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 使用 listen: false 避免频繁重建，只在需要时手动获取
    final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.meeting.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: '会议详情',
            onPressed: () => _showMeetingInfo(context, meetingProvider),
          ),
          IconButton(
            icon: Icon(_showParticipants ? Icons.people : Icons.people_outline),
            tooltip: _showParticipants ? '隐藏参与者' : '显示参与者',
            onPressed: () {
              final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
              setState(() {
                _showParticipants = !_showParticipants;
              });
              // 显示时开始刷新，隐藏时停止刷新
              if (_showParticipants) {
                meetingProvider.loadParticipants();
                meetingProvider.startParticipantsRefresh(shouldRefresh: true);
              } else {
                meetingProvider.stopParticipantsRefresh();
              }
            },
          ),
          IconButton(
            icon: Icon(_showChat ? Icons.chat_bubble : Icons.chat_bubble_outline),
            tooltip: _showChat ? '隐藏聊天' : '显示聊天',
            onPressed: () {
              setState(() {
                _showChat = !_showChat;
              });
              // 显示聊天时，立即加载一次消息并开始定期刷新
              if (_showChat) {
                _loadMessages();
                final meetingProvider = Provider.of<MeetingProvider>(context, listen: false);
                _loadMessagesPeriodically(meetingProvider);
              }
            },
          ),
        ],
      ),
      body: Row(
        children: [
          // 视频区域
          Expanded(
            flex: (_showChat || _showParticipants) ? 2 : 1,
            child: _buildVideoArea(meetingProvider),
          ),
          // 参与者列表
          if (_showParticipants)
            SizedBox(
              width: 250,
              child: _buildParticipantsArea(meetingProvider),
            ),
          // 聊天区域
          if (_showChat)
            SizedBox(
              width: 300,
              child: _buildChatArea(),
            ),
        ],
      ),
      bottomNavigationBar: _buildControlBar(meetingProvider),
    );
  }

  Widget _buildVideoArea(MeetingProvider meetingProvider) {
    final hasLocalStream = _localRenderer.srcObject != null;
    final totalVideos = (hasLocalStream ? 1 : 0) + _remoteRenderers.length;
    
    return Container(
      color: Colors.black,
      child: totalVideos == 0
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text(
                    '等待其他参与者加入...',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            )
          : GridView.builder(
              // 禁用滚动，避免布局移动
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                // 固定为 2 列，避免动态变化导致布局移动
                crossAxisCount: 2,
                childAspectRatio: 16 / 9,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: totalVideos,
              itemBuilder: (context, index) {
                // 如果有本地流，第一个显示本地视频
                if (hasLocalStream && index == 0) {
                  return Stack(
                    children: [
                      RTCVideoView(_localRenderer, mirror: true),
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            '我',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  );
                } else {
                  // 远程视频（如果有本地流，index 需要减 1）
                  final remoteIndex = hasLocalStream ? index - 1 : index;
                  if (remoteIndex >= 0 && remoteIndex < _remoteRenderers.length) {
                    return RTCVideoView(_remoteRenderers[remoteIndex]);
                  }
                  // 如果索引超出范围，返回空容器（不应该发生）
                  return Container();
                }
              },
            ),
    );
  }

  Widget _buildChatArea() {
    return Container(
      color: Colors.grey[100],
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue,
            child: const Row(
              children: [
                Icon(Icons.chat, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  '聊天',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _messageScrollController,
              padding: const EdgeInsets.all(8),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                final isSystemMessage = message.messageType == 'system';
                
                if (isSystemMessage) {
                  // 系统消息样式（居中显示，灰色背景）
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            message.content,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[700],
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                
                // 普通消息样式
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        child: Text(message.senderUserId.toString()),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '用户 ${message.senderUserId}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            Text(message.content),
                            Text(
                              _formatTime(message.sentAt),
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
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
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: const InputDecoration(
                      hintText: '输入消息...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: _sendMessage,
                  color: Colors.blue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlBar(MeetingProvider meetingProvider) {
    // 使用 Consumer 只监听 isMuted 和 isVideoOn 的变化
    return Consumer<MeetingProvider>(
      builder: (context, provider, child) {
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
              IconButton(
                icon: Icon(provider.isMuted ? Icons.mic_off : Icons.mic),
                onPressed: () {
                  provider.toggleMute();
                },
                color: provider.isMuted ? Colors.red : Colors.blue,
              ),
              IconButton(
                icon: Icon(provider.isVideoOn ? Icons.videocam : Icons.videocam_off),
                onPressed: () {
                  provider.toggleVideo();
                },
                color: provider.isVideoOn ? Colors.blue : Colors.red,
              ),
              IconButton(
                icon: const Icon(Icons.switch_camera),
                onPressed: () => provider.switchCamera(),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _leaveMeeting,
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
      },
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  /// 显示会议详情对话框
  Future<void> _showMeetingInfo(BuildContext context, MeetingProvider meetingProvider) async {
    // 如果没有邀请码，尝试创建一个
    if (meetingProvider.currentInvitation == null) {
      await meetingProvider.createInvitation();
    }

    final invitation = meetingProvider.currentInvitation;

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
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
                    if (mounted && context.mounted) {
                      Navigator.of(context).pop();
                      _showMeetingInfo(context, meetingProvider);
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
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 构建信息行（带复制功能）
  Widget _buildInfoRow(BuildContext context, {required String label, required String value, required IconData icon, String? helpText}) {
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
              Tooltip(
                message: helpText,
                child: Icon(Icons.help_outline, size: 14, color: Colors.grey[500]),
              ),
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
                tooltip: '复制',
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

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  /// 构建参与者列表区域
  Widget _buildParticipantsArea(MeetingProvider meetingProvider) {
    final participants = meetingProvider.participants;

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
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.blue,
                            child: Text(
                              participant.nickname.isNotEmpty
                                  ? participant.nickname[0].toUpperCase()
                                  : participant.username.isNotEmpty
                                      ? participant.username[0].toUpperCase()
                                      : '?',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          title: Text(
                            participant.nickname.isNotEmpty
                                ? participant.nickname
                                : participant.username.isNotEmpty
                                    ? participant.username
                                    : '用户 ${participant.userId}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            participant.username.isNotEmpty
                                ? '@${participant.username}'
                                : '用户ID: ${participant.userId}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                          trailing: Text(
                            _formatTime(participant.joinedAt),
                            style: TextStyle(fontSize: 10, color: Colors.grey[600]),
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

