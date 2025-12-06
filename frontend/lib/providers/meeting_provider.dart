import 'package:flutter/foundation.dart';
import '../models/meeting.dart';
import '../services/api_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../utils/error_handler.dart';
import 'meeting/voice_detection_mixin.dart';
import 'meeting/participant_manager.dart';
import 'meeting/host_controls.dart';

/// 会议状态管理
class MeetingProvider with ChangeNotifier, VoiceDetectionMixin, ParticipantManagerMixin, HostControlsMixin {
  final ApiService _apiService;
  final SignalingService _signalingService;
  final WebRTCService _webrtcService;
  
  // 暴露 webrtcService 供外部访问
  WebRTCService get webrtcService => _webrtcService;

  // 公开访问服务（用于界面直接使用）
  SignalingService get signalingService => _signalingService;
  @override
  ApiService get apiService => _apiService;

  MeetingProvider(this._apiService, this._signalingService, this._webrtcService);

  // 核心状态
  Meeting? _currentMeeting;
  Invitation? _currentInvitation;
  bool _isLoading = false;
  String? _error;
  bool _isInMeeting = false;

  // 覆盖混入中的抽象getter
  @override
  Meeting? get currentMeeting => _currentMeeting;

  // Getters
  Invitation? get currentInvitation => _currentInvitation;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isInMeeting => _isInMeeting;

  // 错误处理（供混入使用）
  @override
  void setError(String? error) {
    _error = error;
  }

  /// 创建会议
  Future<Meeting?> createMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    debugPrint('📝 [用户操作] 开始创建会议 - 标题: $title, 描述: $description, 最大参与者: $maxParticipants');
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
      debugPrint('📋 [用户操作] 会议创建成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');
      
      // 自动创建邀请码
      try {
        _currentInvitation = await _apiService.createInvitation(meeting.id);
        debugPrint('🎫 [用户操作] 邀请码创建成功 - 会议ID: ${meeting.id}, 邀请码: ${_currentInvitation?.inviteCode}');
      } catch (e) {
        debugPrint('⚠️ [用户操作] 创建邀请码失败: $e');
        // 不阻止会议创建，邀请码可以稍后手动创建
      }
      
      _isLoading = false;
      notifyListeners();
      return meeting;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '创建会议失败，请稍后重试');
      _isLoading = false;
      debugPrint('❌ [用户操作] 创建会议失败 - 标题: $title, 错误: $e');
      notifyListeners();
      return null;
    }
  }

  /// 创建会议并自动加入（用于创建会议后直接进入）
  Future<bool> createAndJoinMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    debugPrint('🚀 [用户操作] 开始创建会议并自动加入 - 标题: $title');
    final meeting = await createMeeting(title, description: description, maxParticipants: maxParticipants);
    if (meeting == null) {
      debugPrint('❌ [用户操作] 创建会议并自动加入失败 - 会议创建失败');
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
      debugPrint('✅ [用户操作] 创建会议并自动加入成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '创建并加入会议失败，请稍后重试');
      debugPrint('❌ [用户操作] 创建会议并自动加入失败 - 会议ID: ${meeting.id}, 错误: $e');
      notifyListeners();
      return false;
    }
  }

  /// 加入会议（只需要邀请码）
  Future<bool> joinMeeting(String inviteCode) async {
    debugPrint('🚪 [用户操作] 开始加入会议 - 邀请码: $inviteCode');
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // 通过 API 加入会议（只需要邀请码）
      final meeting = await _apiService.joinMeeting(inviteCode);
      _currentMeeting = meeting;
      debugPrint('📋 [用户操作] 会议信息获取成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');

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
      if (participants.isEmpty) {
        await Future.delayed(const Duration(milliseconds: 300));
        await loadParticipants();
      }
      
      // 设置语音活动检测
      setupVoiceDetection(_webrtcService);
      
      _isInMeeting = true;
      _isLoading = false;
      debugPrint('✅ [用户操作] 加入会议成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      _isLoading = false;
      debugPrint('❌ [用户操作] 加入会议失败 - 邀请码: $inviteCode, 错误: $e');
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
      clearParticipants();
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
  @override
  Future<void> leaveMeeting() async {
    if (_currentMeeting != null) {
      // 发送离开会议的 API 请求（会触发系统消息）
      try {
        await _apiService.leaveMeeting(_currentMeeting!.id);
      } catch (e) {
        debugPrint('离开会议 API 调用失败: $e');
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
    clearParticipants();
    _isInMeeting = false;
    notifyListeners();
  }

  /// 获取当前用户是否被主持人禁言
  bool isMutedByHost(int? currentUserId) {
    if (_currentMeeting == null || currentUserId == null) return false;
    final participant = participants.firstWhere(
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
  /// 返回 true 表示成功切换，false 表示被阻止（被禁言时尝试开启麦克风）
  Future<bool> toggleMute({int? currentUserId}) async {
    final currentMutedState = _webrtcService.isMuted;
    final newMutedState = !currentMutedState;
    debugPrint('🎤 [用户操作] 切换麦克风 - 用户ID: $currentUserId, 当前状态: ${currentMutedState ? "静音" : "开启"}, 目标状态: ${newMutedState ? "静音" : "开启"}');
    
    // 检测是否被主持人禁言
    if (currentUserId != null && isMutedByHost(currentUserId)) {
      // 如果当前是静音状态（isMuted == true），说明用户想开启麦克风
      // 被禁言时不能自己开启麦克风，应该阻止
      if (_webrtcService.isMuted) {
        // 被禁言时不能开启麦克风
        debugPrint('⚠️ [用户操作] 切换麦克风被阻止 - 用户ID: $currentUserId, 原因: 已被主持人禁言，无法开启麦克风');
        return false;
      }
      // 如果当前不是静音状态（isMuted == false），说明用户想关闭麦克风
      // 被禁言时允许关闭麦克风（虽然已经是关闭状态，但允许操作）
    }
    
    await _webrtcService.toggleMute();
    debugPrint('✅ [用户操作] 切换麦克风成功 - 用户ID: $currentUserId, 新状态: ${newMutedState ? "静音" : "开启"}');
    notifyListeners();
    return true;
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

  /// 转交主持人身份（仅当前主持人）
  /// 覆盖混入方法以更新本地会议信息
  @override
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

  /// 更新会议信息（供参与者管理器使用）
  @override
  void updateMeeting(Meeting meeting) {
    _currentMeeting = meeting;
  }
}
