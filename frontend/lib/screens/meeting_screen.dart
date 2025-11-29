import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    _initRenderers();
    _setupListeners();
    _loadMessages();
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
      if (stream != null) {
        _localRenderer.srcObject = stream;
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

    // 监听聊天消息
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
  }

  Future<void> _loadMessages() async {
    // 消息通过 WebSocket 实时接收，这里可以加载历史消息
    // 暂时跳过，因为需要 ApiService，可以通过 Provider 获取
    // 或者通过 MeetingProvider 添加获取消息的方法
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

      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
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
    final meetingProvider = Provider.of<MeetingProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.meeting.title),
        actions: [
          IconButton(
            icon: Icon(_showChat ? Icons.chat_bubble : Icons.chat_bubble_outline),
            onPressed: () {
              setState(() {
                _showChat = !_showChat;
              });
            },
          ),
        ],
      ),
      body: Row(
        children: [
          // 视频区域
          Expanded(
            flex: _showChat ? 2 : 1,
            child: _buildVideoArea(meetingProvider),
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
    return Container(
      color: Colors.black,
      child: _remoteRenderers.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  const Text(
                    '等待其他参与者加入...',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _remoteRenderers.length == 1 ? 1 : 2,
                childAspectRatio: 16 / 9,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: _remoteRenderers.length + 1, // +1 for local video
              itemBuilder: (context, index) {
                if (index == 0) {
                  // 本地视频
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
                  // 远程视频
                  return RTCVideoView(_remoteRenderers[index - 1]);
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
            icon: Icon(meetingProvider.isMuted ? Icons.mic_off : Icons.mic),
            onPressed: () => meetingProvider.toggleMute(),
            color: meetingProvider.isMuted ? Colors.red : Colors.blue,
          ),
          IconButton(
            icon: Icon(meetingProvider.isVideoOn ? Icons.videocam : Icons.videocam_off),
            onPressed: () => meetingProvider.toggleVideo(),
            color: meetingProvider.isVideoOn ? Colors.blue : Colors.red,
          ),
          IconButton(
            icon: const Icon(Icons.switch_camera),
            onPressed: () => meetingProvider.switchCamera(),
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
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

