import 'package:flutter/foundation.dart';
import '../models/meeting.dart';
import '../services/api_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../services/voice_activity_detector.dart';
import '../utils/error_handler.dart';

/// 会议状态管理
class MeetingProvider with ChangeNotifier {
  final ApiService _apiService;
  final SignalingService _signalingService;
  final WebRTCService _webrtcService;
  final VoiceActivityDetector _voiceDetector = VoiceActivityDetector();
  
  // 暴露 webrtcService 供外部访问
  WebRTCService get webrtcService => _webrtcService;
  
  // 暴露语音检测器
  VoiceActivityDetector get voiceDetector => _voiceDetector;
  
  // 当前说话者
  int? _currentSpeaker;
  int? get currentSpeaker => _currentSpeaker;

  MeetingProvider(this._apiService, this._signalingService, this._webrtcService);

  // 公开访问服务（用于界面直接使用）
  SignalingService get signalingService => _signalingService;
  ApiService get apiService => _apiService;

  Meeting? _currentMeeting;
  Invitation? _currentInvitation;
  List<Participant> _participants = [];
  bool _isLoading = false;
  String? _error;
  bool _isInMeeting = false;

  Meeting? get currentMeeting => _currentMeeting;
  Invitation? get currentInvitation => _currentInvitation;
  List<Participant> get participants => _participants;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isInMeeting => _isInMeeting;

  /// 创建会议
  Future<Meeting?> createMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final meeting = await _apiService.createMeeting(
        CreateMeetingRequest(
          title: title,
          description: description,
          maxParticipants: maxParticipants,
        ),
      );

      _currentMeeting = meeting;
      
      // 自动创建邀请码
      try {
        _currentInvitation = await _apiService.createInvitation(meeting.id);
      } catch (e) {
        print('创建邀请码失败: $e');
        // 不阻止会议创建，邀请码可以稍后手动创建
      }
      
      _isLoading = false;
      notifyListeners();
      return meeting;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '创建会议失败，请稍后重试');
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// 创建会议并自动加入（用于创建会议后直接进入）
  Future<bool> createAndJoinMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    final meeting = await createMeeting(title, description: description, maxParticipants: maxParticipants);
    if (meeting == null) {
      return false;
    }

    // 自动加入会议
    try {
      // 先连接信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 1000));
      
      // 初始化 WebRTC（只获取音频，不获取视频）
      try {
        await _webrtcService.initialize();
      } catch (e) {
        // 如果获取音频流失败，仍然允许进入会议
        debugPrint('警告: 获取音频流失败，但继续进入会议: $e');
        // 可以继续，或者提示用户
      }
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      // 立即拉取最新的在线用户列表
      await loadParticipants();
      
      _isInMeeting = true;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '创建并加入会议失败，请稍后重试');
      notifyListeners();
      return false;
    }
  }

  /// 加入会议（只需要邀请码）
  Future<bool> joinMeeting(String inviteCode) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // 通过 API 加入会议（只需要邀请码）
      final meeting = await _apiService.joinMeeting(inviteCode);
      _currentMeeting = meeting;

      // 连接到信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 1000));

      // 初始化 WebRTC（只获取音频，不获取视频）
      try {
        await _webrtcService.initialize();
      } catch (e) {
        // 如果获取音频流失败，仍然允许进入会议
        debugPrint('警告: 获取音频流失败，但继续进入会议: $e');
      }
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));

      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      // 等待一下确保数据库事务已提交
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 立即拉取最新的在线用户列表（包括自己）
      await loadParticipants();
      
      // 如果第一次加载失败或参与者列表为空，再尝试一次
      if (_participants.isEmpty) {
        await Future.delayed(const Duration(milliseconds: 300));
        await loadParticipants();
      }
      
      // 设置语音活动检测
      _setupVoiceDetection();
      
      _isInMeeting = true;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// 创建邀请码
  Future<Invitation?> createInvitation({int expiresInMinutes = 60, int maxUses = 10}) async {
    if (_currentMeeting == null) {
      _error = '当前没有会议';
      notifyListeners();
      return null;
    }

    try {
      _currentInvitation = await _apiService.createInvitation(
        _currentMeeting!.id,
        expiresInMinutes: expiresInMinutes,
        maxUses: maxUses,
      );
      notifyListeners();
      return _currentInvitation;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '创建邀请码失败，请稍后重试');
      notifyListeners();
      return null;
    }
  }

  /// 结束会议（仅主持人）
  Future<bool> endMeeting() async {
    if (_currentMeeting == null) {
      _error = '当前没有进行中的会议';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _apiService.endMeeting(_currentMeeting!.id);
      
      // 断开 WebSocket 连接
      await _signalingService.disconnect();
      
      // 清理 WebRTC
      await _webrtcService.dispose();
      
      // 清理状态
      _currentMeeting = null;
      _currentInvitation = null;
      _participants = [];
      _isInMeeting = false;
      
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// 离开会议
  Future<void> leaveMeeting() async {
    if (_currentMeeting != null) {
      // 发送离开会议的 API 请求（会触发系统消息）
      try {
        await _apiService.leaveMeeting(_currentMeeting!.id);
      } catch (e) {
        print('离开会议 API 调用失败: $e');
        // 继续执行清理，不阻止离开
      }
    }
    
    // WebRTC 媒体功能已屏蔽，但保留清理接口
    try {
      await _webrtcService.dispose();
    } catch (e) {
      debugPrint('⚠️ WebRTC dispose 失败（可能已屏蔽）: $e');
    }
    await _signalingService.disconnect();
    _currentMeeting = null;
    _currentInvitation = null;
    _participants = [];
    _isInMeeting = false;
    notifyListeners();
  }

  /// 获取当前用户是否被主持人禁言
  bool isMutedByHost(int? currentUserId) {
    if (_currentMeeting == null || currentUserId == null) return false;
    final participant = _participants.firstWhere(
      (p) => p.userId == currentUserId,
      orElse: () => Participant(
        userId: currentUserId,
        username: '',
        nickname: '',
        role: 'participant',
        joinedAt: DateTime.now(),
      ),
    );
    return participant.isMutedByHost;
  }

  /// 切换静音
  Future<void> toggleMute({int? currentUserId}) async {
    // 如果被主持人禁言，且尝试开启麦克风，则阻止
    if (currentUserId != null && isMutedByHost(currentUserId) && _webrtcService.isMuted) {
      // 被禁言时不能自己开启麦克风
      return;
    }
    
    await _webrtcService.toggleMute();
    notifyListeners();
  }

  /// 强制静音（被主持人禁言时调用）
  Future<void> forceMute() async {
    await _webrtcService.forceMute();
    notifyListeners();
  }

  /// 切换视频
  Future<void> toggleVideo() async {
    await _webrtcService.toggleVideo();
    notifyListeners();
  }

  /// 切换摄像头
  Future<void> switchCamera() async {
    await _webrtcService.switchCamera();
    notifyListeners();
  }

  bool get isMuted => _webrtcService.isMuted;
  bool get isVideoOn => _webrtcService.isVideoOn;

  /// 获取参与者列表
  Future<void> loadParticipants() async {
    if (_currentMeeting == null) {
      return;
    }

    try {
      // 同时检查会议状态
      final meeting = await _apiService.getMeeting(_currentMeeting!.id);
      
      // 如果会议已结束，自动退出
      if (!meeting.isActive) {
        debugPrint('会议已结束，自动退出');
        await leaveMeeting();
        return;
      }
      
      // 更新会议信息（包括状态）
      _currentMeeting = meeting;
      
      final newParticipants = await _apiService.getParticipants(_currentMeeting!.id);
      
      // 创建现有参与者的映射（按 userId）以快速查找
      final existingMap = <int, Participant>{};
      for (final p in _participants) {
        existingMap[p.userId] = p;
      }
      
      // 合并新参与者列表，保留现有参与者的麦克风状态
      final updatedParticipants = newParticipants.map((newP) {
        final existing = existingMap[newP.userId];
        if (existing != null) {
          // 如果参与者已存在，保留其麦克风状态（除非新数据有更新）
          return existing.isMuted != newP.isMuted || existing.isMutedByHost != newP.isMutedByHost
              ? newP
              : existing.copyWith(
                  isMuted: newP.isMuted,
                  isMutedByHost: newP.isMutedByHost,
                );
        }
        // 新参与者，直接使用
        return newP;
      }).toList();
      
      // 检查是否有变化（新增、删除或状态变化）
      bool hasChanges = updatedParticipants.length != _participants.length;
      if (!hasChanges) {
        // 检查每个参与者的状态是否有变化
        for (final newP in updatedParticipants) {
          final oldP = existingMap[newP.userId];
          if (oldP == null || 
              oldP.isMuted != newP.isMuted || 
              oldP.isMutedByHost != newP.isMutedByHost ||
              oldP.role != newP.role ||
              oldP.username != newP.username ||
              oldP.nickname != newP.nickname) {
            hasChanges = true;
            break;
          }
        }
      }
      
      // 只在参与者真正变化时才更新并通知
      if (hasChanges) {
        _participants = updatedParticipants;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('获取参与者列表失败: $e');
      debugPrint('会议ID: ${_currentMeeting!.id}');
      // 不显示错误，静默失败
    }
  }

  /// 更新参与者的麦克风状态（通过 WebSocket 消息）
  void updateParticipantMuteStatus(int userId, bool isMuted, {bool? byHost}) {
    final index = _participants.indexWhere((p) => p.userId == userId);
    if (index != -1) {
      final participant = _participants[index];
      final isMutedByHost = byHost == true ? isMuted : (byHost == false ? false : participant.isMutedByHost);
      _participants[index] = participant.copyWith(
        isMuted: isMuted,
        isMutedByHost: isMutedByHost,
      );
      notifyListeners();
    }
  }

  /// 更新参与者的信号强度（通过 WebSocket 消息）
  void updateParticipantSignalStrength(int userId, int signalStrength) {
    final index = _participants.indexWhere((p) => p.userId == userId);
    if (index != -1) {
      final participant = _participants[index];
      _participants[index] = participant.copyWith(
        signalStrength: signalStrength,
      );
      notifyListeners();
    }
  }

  /// 通过 WebSocket 消息添加参与者（实时更新）
  void addParticipantFromWebSocket({
    required int userId,
    required String username,
    required String nickname,
  }) {
    // 检查是否已存在
    if (_participants.any((p) => p.userId == userId)) {
      // 如果已存在，只更新用户名和昵称（保留其他状态）
      final index = _participants.indexWhere((p) => p.userId == userId);
      if (index != -1) {
        final existing = _participants[index];
        _participants[index] = Participant(
          userId: userId,
          username: username,
          nickname: nickname,
          role: existing.role,
          joinedAt: existing.joinedAt,
          isMuted: existing.isMuted,
          isMutedByHost: existing.isMutedByHost,
        );
        notifyListeners();
      }
      return;
    }

    // 判断是否是主持人
    final isHost = _currentMeeting?.hostUserId == userId;
    
    // 添加新参与者（使用当前时间作为加入时间，后续API调用会更新）
    _participants.add(Participant(
      userId: userId,
      username: username,
      nickname: nickname,
      role: isHost ? 'host' : 'participant',
      joinedAt: DateTime.now(), // 临时时间，后续API调用会更新
      isMuted: false,
      isMutedByHost: false,
    ));
    
    notifyListeners();
    
    // 异步获取完整信息（包括准确的加入时间、角色等）
    if (_currentMeeting != null) {
      loadParticipants().catchError((e) {
        debugPrint('实时添加参与者后获取完整信息失败: $e');
      });
    }
  }

  /// 通过 WebSocket 消息移除参与者（实时更新）
  void removeParticipantFromWebSocket(int userId) {
    final index = _participants.indexWhere((p) => p.userId == userId);
    if (index != -1) {
      _participants.removeAt(index);
      notifyListeners();
    }
  }

  /// 控制参与者的麦克风（仅主持人）
  Future<bool> controlParticipantMute(int userId, bool isMuted) async {
    if (_currentMeeting == null) {
      return false;
    }

    try {
      await _apiService.controlParticipantMute(_currentMeeting!.id, userId, isMuted);
      // 立即更新本地状态（标记为被主持人控制）
      updateParticipantMuteStatus(userId, isMuted, byHost: true);
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '控制麦克风失败');
      notifyListeners();
      return false;
    }
  }

  /// 移除参会者（仅主持人）
  Future<bool> removeParticipant(int userId) async {
    if (_currentMeeting == null) {
      return false;
    }

    try {
      await _apiService.removeParticipant(_currentMeeting!.id, userId);
      // 立即从本地列表中移除
      removeParticipantFromWebSocket(userId);
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '移除参会者失败');
      notifyListeners();
      return false;
    }
  }

  /// 转交主持人身份（仅当前主持人）
  Future<bool> transferHost(int newHostUserId) async {
    if (_currentMeeting == null) {
      return false;
    }

    try {
      await _apiService.transferHost(_currentMeeting!.id, newHostUserId);
      // 更新本地会议信息中的主持人ID
      final oldHostUserId = _currentMeeting!.hostUserId;
      _currentMeeting = Meeting(
        id: _currentMeeting!.id,
        meetingId: _currentMeeting!.meetingId,
        title: _currentMeeting!.title,
        description: _currentMeeting!.description,
        hostUserId: newHostUserId,
        maxParticipants: _currentMeeting!.maxParticipants,
        startTime: _currentMeeting!.startTime,
        endTime: _currentMeeting!.endTime,
        createdAt: _currentMeeting!.createdAt,
        isActive: _currentMeeting!.isActive,
      );
      // 更新参与者角色：原主持人变为participant，新主持人变为host
      updateParticipantRole(oldHostUserId, 'participant');
      updateParticipantRole(newHostUserId, 'host');
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '转交主持人身份失败');
      notifyListeners();
      return false;
    }
  }

  /// 更新参与者的角色
  void updateParticipantRole(int userId, String newRole) {
    final index = _participants.indexWhere((p) => p.userId == userId);
    if (index != -1) {
      final participant = _participants[index];
      _participants[index] = participant.copyWith(role: newRole);
      notifyListeners();
    }
  }

  // 用于控制是否应该刷新参与者列表（由 UI 控制）
  bool _shouldRefreshParticipants = false;

  /// 刷新参与者列表（定期调用）
  void startParticipantsRefresh({bool shouldRefresh = false}) {
    _shouldRefreshParticipants = shouldRefresh;
    _refreshParticipantsIfNeeded();
  }

  void _refreshParticipantsIfNeeded() {
    // 每15秒刷新一次参与者列表（仅在需要时），作为兜底机制
    // 主要依赖 WebSocket 实时更新，定期刷新确保数据同步
    Future.delayed(const Duration(seconds: 15), () {
      if (_isInMeeting && _currentMeeting != null && _shouldRefreshParticipants) {
        loadParticipants();
        _refreshParticipantsIfNeeded(); // 继续检查
      }
    });
  }

  /// 停止刷新参与者列表
  void stopParticipantsRefresh() {
    _shouldRefreshParticipants = false;
  }
  
  /// 设置语音活动检测
  void _setupVoiceDetection() {
    // 监听远程流变化
    _webrtcService.remoteStreamsStream.listen((streams) {
      // 当有新的远程流时，尝试将其添加到语音检测器
      // 注意：需要将流与参与者ID关联
      // 由于WebRTC流不直接包含用户ID，我们需要通过其他方式关联
      // 这里暂时使用一个简化的方法
    });
    
    // 监听说话者变化
    _voiceDetector.speakingStream.listen((speakingUserId) {
      _currentSpeaker = speakingUserId;
      notifyListeners();
    });
  }

  /// 检查会议状态（用于重连后检查）
  Future<bool> checkMeetingStatus() async {
    if (_currentMeeting == null) {
      return false;
    }

    try {
      final meeting = await _apiService.getMeeting(_currentMeeting!.id);
      _currentMeeting = meeting;
      return meeting.isActive;
    } catch (e) {
      debugPrint('检查会议状态失败: $e');
      // 如果检查失败，假设会议仍然活跃（避免误退出）
      return true;
    }
  }
}

