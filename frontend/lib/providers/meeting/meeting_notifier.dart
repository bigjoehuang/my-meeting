import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../models/meeting.dart';
import '../../services/api_service.dart';
import '../../services/signaling_service.dart';
import '../../services/webrtc_service.dart';
import '../../services/voice_activity_detector.dart';
import '../../utils/error_handler.dart';
import '../services_providers.dart';
import 'meeting_state.dart';

part 'meeting_notifier.g.dart';

/// 会议状态管理 Notifier
@riverpod
class MeetingNotifier extends _$MeetingNotifier {
  // 服务引用
  late ApiService _apiService;
  late SignalingService _signalingService;
  late WebRTCService _webrtcService;
  
  // 语音检测器
  final VoiceActivityDetector _voiceDetector = VoiceActivityDetector();
  
  // 参与者刷新控制
  bool _shouldRefreshParticipants = false;
  Timer? _refreshTimer;
  
  // 标记是否已销毁（用于防止在已销毁后更新状态）
  bool _isDisposed = false;

  @override
  MeetingState build() {
    // 获取服务
    _apiService = ref.read(apiServiceProvider);
    _signalingService = ref.read(signalingServiceProvider);
    _webrtcService = ref.read(webrtcServiceProvider);
    
    // 注册销毁回调
    ref.onDispose(() {
      _isDisposed = true;
      _shouldRefreshParticipants = false;
      _refreshTimer?.cancel();
      _refreshTimer = null;
    });
    
    return const MeetingState();
  }
  
  // ==================== Getters ====================
  
  /// 获取 WebRTC 服务（供外部访问）
  WebRTCService get webrtcService => _webrtcService;
  
  /// 获取信令服务（供外部访问）
  SignalingService get signalingService => _signalingService;
  
  /// 获取 API 服务（供外部访问）
  ApiService get apiService => _apiService;
  
  /// 获取参与者列表
  List<Participant> get participants => state.participants;
  
  /// 获取当前会议
  Meeting? get currentMeeting => state.currentMeeting;
  
  /// 是否静音
  bool get isMuted => _webrtcService.isMuted;
  
  /// 视频是否开启
  bool get isVideoOn => _webrtcService.isVideoOn;
  
  /// 当前说话者
  int? get currentSpeaker => state.currentSpeaker;

  // ==================== 会议管理 ====================

  /// 创建会议
  Future<Meeting?> createMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    debugPrint('📝 [用户操作] 开始创建会议 - 标题: $title, 描述: $description, 最大参与者: $maxParticipants');
    state = state.copyWith(isLoading: true, error: null);

    try {
      final meeting = await _apiService.createMeeting(
        CreateMeetingRequest(
          title: title,
          description: description,
          maxParticipants: maxParticipants,
        ),
      );

      debugPrint('📋 [用户操作] 会议创建成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');
      
      // 自动创建邀请码
      Invitation? invitation;
      try {
        invitation = await _apiService.createInvitation(meeting.id);
        debugPrint('🎫 [用户操作] 邀请码创建成功 - 会议ID: ${meeting.id}, 邀请码: ${invitation.inviteCode}');
      } catch (e) {
        debugPrint('⚠️ [用户操作] 创建邀请码失败: $e');
        // 不阻止会议创建，邀请码可以稍后手动创建
      }
      
      if (!_isDisposed) {
        state = state.copyWith(
          currentMeeting: meeting,
          currentInvitation: invitation,
          isLoading: false,
        );
      }
      
      return meeting;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '创建会议失败，请稍后重试');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      debugPrint('❌ [用户操作] 创建会议失败 - 标题: $title, 错误: $e');
      return null;
    }
  }

  /// 创建会议并自动加入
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
        debugPrint('警告: 获取音频流失败，但继续进入会议: $e');
      }
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      // 立即拉取最新的在线用户列表
      await loadParticipants();
      
      if (!_isDisposed) {
        state = state.copyWith(isInMeeting: true);
      }
      debugPrint('✅ [用户操作] 创建会议并自动加入成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '创建并加入会议失败，请稍后重试');
      state = state.copyWith(
        error: errorMessage,
      );
      debugPrint('❌ [用户操作] 创建会议并自动加入失败 - 会议ID: ${meeting.id}, 错误: $e');
      return false;
    }
  }

  /// 加入会议（只需要邀请码）
  Future<bool> joinMeeting(String inviteCode) async {
    debugPrint('🚪 [用户操作] 开始加入会议 - 邀请码: $inviteCode');
    state = state.copyWith(isLoading: true, error: null);

    try {
      // 通过 API 加入会议（只需要邀请码）
      final meeting = await _apiService.joinMeeting(inviteCode);
      debugPrint('📋 [用户操作] 会议信息获取成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');

      // 连接到信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 1000));

      // 初始化 WebRTC（只获取音频，不获取视频）
      try {
        await _webrtcService.initialize();
      } catch (e) {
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
      if (state.participants.isEmpty) {
        await Future.delayed(const Duration(milliseconds: 300));
        await loadParticipants();
      }
      
      // 设置语音活动检测
      setupVoiceDetection();
      
      if (!_isDisposed) {
        state = state.copyWith(
          currentMeeting: meeting,
          isInMeeting: true,
          isLoading: false,
        );
      }
      
      debugPrint('✅ [用户操作] 加入会议成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      debugPrint('❌ [用户操作] 加入会议失败 - 邀请码: $inviteCode, 错误: $e');
      return false;
    }
  }

  /// 创建邀请码
  Future<Invitation?> createInvitation({int expiresInMinutes = 60, int maxUses = 10}) async {
    if (state.currentMeeting == null) {
      state = state.copyWith(error: '当前没有会议');
      return null;
    }

    try {
      final invitation = await _apiService.createInvitation(
        state.currentMeeting!.id,
        expiresInMinutes: expiresInMinutes,
        maxUses: maxUses,
      );
      state = state.copyWith(currentInvitation: invitation);
      return invitation;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '创建邀请码失败，请稍后重试');
      state = state.copyWith(error: errorMessage);
      return null;
    }
  }

  /// 结束会议（仅主持人）
  Future<bool> endMeeting() async {
    if (state.currentMeeting == null) {
      state = state.copyWith(error: '当前没有进行中的会议');
      return false;
    }

    state = state.copyWith(isLoading: true, error: null);

    try {
      await _apiService.endMeeting(state.currentMeeting!.id);
      
      // 断开 WebSocket 连接
      await _signalingService.disconnect();
      
      // 清理 WebRTC
      await _webrtcService.dispose();
      
      // 清理状态
      if (!_isDisposed) {
        state = const MeetingState();
      }
      
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      return false;
    }
  }

  /// 离开会议
  Future<void> leaveMeeting() async {
    if (state.currentMeeting != null) {
      // 发送离开会议的 API 请求（会触发系统消息）
      try {
        await _apiService.leaveMeeting(state.currentMeeting!.id);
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
    
    // 清理状态
    if (!_isDisposed) {
      state = const MeetingState();
    }
  }

  // ==================== 参与者管理 ====================

  /// 获取参与者列表
  Future<void> loadParticipants() async {
    if (state.currentMeeting == null) {
      return;
    }

    try {
      // 同时检查会议状态
      final meeting = await _apiService.getMeeting(state.currentMeeting!.id);
      
      // 如果会议已结束，自动退出
      if (!meeting.isActive) {
        debugPrint('会议已结束，自动退出');
        await leaveMeeting();
        return;
      }
      
      // 检查是否已销毁
      if (_isDisposed) {
        return;
      }
      
      // 更新会议信息（包括状态）
      updateMeeting(meeting);
      
      // 再次检查是否已销毁（异步操作后）
      if (_isDisposed) {
        return;
      }
      
      final newParticipants = await _apiService.getParticipants(state.currentMeeting!.id);
      
      // 再次检查是否已销毁（异步操作后）
      if (_isDisposed) {
        return;
      }
      
      // 创建现有参与者的映射（按 userId）以快速查找
      final existingMap = <int, Participant>{};
      for (final p in state.participants) {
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
      bool hasChanges = updatedParticipants.length != state.participants.length;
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
      
      // 只在参与者真正变化时才更新（检查是否已销毁）
      if (hasChanges && !_isDisposed) {
        state = state.copyWith(participants: updatedParticipants);
      }
    } catch (e) {
      debugPrint('获取参与者列表失败: $e');
      debugPrint('会议ID: ${state.currentMeeting!.id}');
      // 不显示错误，静默失败
    }
  }

  /// 更新参与者的麦克风状态（通过 WebSocket 消息）
  void updateParticipantMuteStatus(int userId, bool isMuted, {bool? byHost}) {
    if (_isDisposed) return;
    final index = state.participants.indexWhere((p) => p.userId == userId);
    if (index != -1 && !_isDisposed) {
      final participant = state.participants[index];
      final isMutedByHost = byHost == true ? isMuted : (byHost == false ? false : participant.isMutedByHost);
      final updatedParticipants = List<Participant>.from(state.participants);
      updatedParticipants[index] = participant.copyWith(
        isMuted: isMuted,
        isMutedByHost: isMutedByHost,
      );
      state = state.copyWith(participants: updatedParticipants);
    }
  }

  /// 更新参与者的信号强度（通过 WebSocket 消息）
  void updateParticipantSignalStrength(int userId, int signalStrength) {
    if (_isDisposed) return;
    final index = state.participants.indexWhere((p) => p.userId == userId);
    if (index != -1 && !_isDisposed) {
      final participant = state.participants[index];
      final updatedParticipants = List<Participant>.from(state.participants);
      updatedParticipants[index] = participant.copyWith(
        signalStrength: signalStrength,
      );
      state = state.copyWith(participants: updatedParticipants);
    }
  }

  /// 通过 WebSocket 消息添加参与者（实时更新）
  void addParticipantFromWebSocket({
    required int userId,
    required String username,
    required String nickname,
  }) {
    if (_isDisposed) return;
    
    // 检查是否已存在
    if (state.participants.any((p) => p.userId == userId)) {
      // 如果已存在，只更新用户名和昵称（保留其他状态）
      final index = state.participants.indexWhere((p) => p.userId == userId);
      if (index != -1 && !_isDisposed) {
        final existing = state.participants[index];
        final updatedParticipants = List<Participant>.from(state.participants);
        updatedParticipants[index] = Participant(
          userId: userId,
          username: username,
          nickname: nickname,
          role: existing.role,
          joinedAt: existing.joinedAt,
          isMuted: existing.isMuted,
          isMutedByHost: existing.isMutedByHost,
        );
        state = state.copyWith(participants: updatedParticipants);
      }
      return;
    }

    // 判断是否是主持人
    final isHost = state.currentMeeting?.hostUserId == userId;
    
    // 添加新参与者（使用当前时间作为加入时间，后续API调用会更新）
    final newParticipant = Participant(
      userId: userId,
      username: username,
      nickname: nickname,
      role: isHost ? 'host' : 'participant',
      joinedAt: DateTime.now(), // 临时时间，后续API调用会更新
      isMuted: false,
      isMutedByHost: false,
    );
    
    if (!_isDisposed) {
      state = state.copyWith(
        participants: [...state.participants, newParticipant],
      );
      
      // 异步获取完整信息（包括准确的加入时间、角色等）
      if (state.currentMeeting != null && !_isDisposed) {
        loadParticipants().catchError((e) {
          debugPrint('实时添加参与者后获取完整信息失败: $e');
        });
      }
    }
  }

  /// 通过 WebSocket 消息移除参与者（实时更新）
  void removeParticipantFromWebSocket(int userId) {
    if (_isDisposed) return;
    final updatedParticipants = state.participants.where((p) => p.userId != userId).toList();
    if (!_isDisposed) {
      state = state.copyWith(participants: updatedParticipants);
    }
  }

  /// 更新参与者的角色
  void updateParticipantRole(int userId, String newRole) {
    if (_isDisposed) return;
    final index = state.participants.indexWhere((p) => p.userId == userId);
    if (index != -1 && !_isDisposed) {
      final participant = state.participants[index];
      final updatedParticipants = List<Participant>.from(state.participants);
      updatedParticipants[index] = participant.copyWith(role: newRole);
      state = state.copyWith(participants: updatedParticipants);
    }
  }

  /// 刷新参与者列表（定期调用）
  void startParticipantsRefresh({bool shouldRefresh = false}) {
    _shouldRefreshParticipants = shouldRefresh;
    _refreshTimer?.cancel();
    
    if (shouldRefresh && !_isDisposed) {
      // 每15秒刷新一次参与者列表（仅在需要时），作为兜底机制
      _refreshTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
        if (_isDisposed || state.currentMeeting == null || !_shouldRefreshParticipants) {
          timer.cancel();
          _refreshTimer = null;
          return;
        }
        loadParticipants();
      });
    }
  }

  /// 停止刷新参与者列表
  void stopParticipantsRefresh() {
    _shouldRefreshParticipants = false;
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  /// 更新会议信息
  void updateMeeting(Meeting meeting) {
    if (!_isDisposed) {
      state = state.copyWith(currentMeeting: meeting);
    }
  }

  // ==================== 主持人控制 ====================

  /// 控制参与者的麦克风（仅主持人）
  Future<bool> controlParticipantMute(int userId, bool isMuted) async {
    if (state.currentMeeting == null) {
      return false;
    }

    final action = isMuted ? '禁言' : '解除禁言';
    debugPrint('🔇 [用户操作] 主持人$action - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId, 操作: $action');
    
    try {
      await _apiService.controlParticipantMute(state.currentMeeting!.id, userId, isMuted);
      // 立即更新本地状态（标记为被主持人控制）
      updateParticipantMuteStatus(userId, isMuted, byHost: true);
      debugPrint('✅ [用户操作] 主持人$action成功 - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '控制麦克风失败');
      state = state.copyWith(error: errorMessage);
      debugPrint('❌ [用户操作] 主持人$action失败 - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId, 错误: $e');
      return false;
    }
  }

  /// 移除参会者（仅主持人）
  Future<bool> removeParticipant(int userId) async {
    if (state.currentMeeting == null) {
      return false;
    }

    try {
      await _apiService.removeParticipant(state.currentMeeting!.id, userId);
      // 立即从本地列表中移除
      removeParticipantFromWebSocket(userId);
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '移除参会者失败');
      state = state.copyWith(error: errorMessage);
      return false;
    }
  }

  /// 转交主持人身份（仅当前主持人）
  Future<bool> transferHost(int newHostUserId) async {
    if (state.currentMeeting == null) {
      return false;
    }

    try {
      await _apiService.transferHost(state.currentMeeting!.id, newHostUserId);
      // 更新本地会议信息中的主持人ID
      final oldHostUserId = state.currentMeeting!.hostUserId;
      final updatedMeeting = Meeting(
        id: state.currentMeeting!.id,
        meetingId: state.currentMeeting!.meetingId,
        title: state.currentMeeting!.title,
        description: state.currentMeeting!.description,
        hostUserId: newHostUserId,
        maxParticipants: state.currentMeeting!.maxParticipants,
        startTime: state.currentMeeting!.startTime,
        endTime: state.currentMeeting!.endTime,
        createdAt: state.currentMeeting!.createdAt,
        isActive: state.currentMeeting!.isActive,
      );
      // 更新参与者角色：原主持人变为participant，新主持人变为host
      updateParticipantRole(oldHostUserId, 'participant');
      updateParticipantRole(newHostUserId, 'host');
      state = state.copyWith(currentMeeting: updatedMeeting);
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '转交主持人身份失败');
      state = state.copyWith(error: errorMessage);
      return false;
    }
  }

  // ==================== 媒体控制 ====================

  /// 获取当前用户是否被主持人禁言
  bool isMutedByHost(int? currentUserId) {
    if (state.currentMeeting == null || currentUserId == null) return false;
    final participant = state.participants.firstWhere(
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
  Future<bool> toggleMute({int? currentUserId}) async {
    final currentMutedState = _webrtcService.isMuted;
    final newMutedState = !currentMutedState;
    debugPrint('🎤 [用户操作] 切换麦克风 - 用户ID: $currentUserId, 当前状态: ${currentMutedState ? "静音" : "开启"}, 目标状态: ${newMutedState ? "静音" : "开启"}');
    
    // 检测是否被主持人禁言
    if (currentUserId != null && isMutedByHost(currentUserId)) {
      // 如果当前是静音状态（isMuted == true），说明用户想开启麦克风
      // 被禁言时不能自己开启麦克风，应该阻止
      if (_webrtcService.isMuted) {
        debugPrint('⚠️ [用户操作] 切换麦克风被阻止 - 用户ID: $currentUserId, 原因: 已被主持人禁言，无法开启麦克风');
        return false;
      }
    }
    
    await _webrtcService.toggleMute();
    debugPrint('✅ [用户操作] 切换麦克风成功 - 用户ID: $currentUserId, 新状态: ${newMutedState ? "静音" : "开启"}');
    return true;
  }

  /// 强制静音（被主持人禁言时调用）
  Future<void> forceMute() async {
    await _webrtcService.forceMute();
  }

  /// 切换视频
  Future<void> toggleVideo() async {
    await _webrtcService.toggleVideo();
  }

  /// 切换摄像头
  Future<void> switchCamera() async {
    await _webrtcService.switchCamera();
  }

  // ==================== 语音检测 ====================

  /// 设置语音活动检测
  void setupVoiceDetection() {
    // 监听远程流变化
    _webrtcService.remoteStreamsStream.listen((streams) {
      // 当有新的远程流时，尝试将其添加到语音检测器
      // 注意：需要将流与参与者ID关联
    });
    
    // 监听说话者变化
    _voiceDetector.speakingStream.listen((speakingUserId) {
      state = state.copyWith(currentSpeaker: speakingUserId);
    });
  }

  /// 获取语音检测器
  VoiceActivityDetector get voiceDetector => _voiceDetector;

  // ==================== 其他 ====================

  /// 检查会议状态（用于重连后检查）
  Future<bool> checkMeetingStatus() async {
    if (state.currentMeeting == null) {
      return false;
    }

    try {
      final meeting = await _apiService.getMeeting(state.currentMeeting!.id);
      state = state.copyWith(currentMeeting: meeting);
      return meeting.isActive;
    } catch (e) {
      debugPrint('检查会议状态失败: $e');
      // 如果检查失败，假设会议仍然活跃（避免误退出）
      return true;
    }
  }
}

