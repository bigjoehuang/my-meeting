import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../models/meeting.dart';
import '../../services/api_service.dart';
import '../../services/signaling_service.dart';
import '../../services/webrtc_service.dart';
import '../../services/voice_activity_detector.dart';
import '../../utils/error_handler.dart';
import '../services_providers.dart';
import '../auth/auth_notifier.dart';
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
  
  // 延迟刷新控制（用于事件驱动更新后的延迟刷新）
  Timer? _delayedRefreshTimer;
  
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
      _delayedRefreshTimer?.cancel();
      _delayedRefreshTimer = null;
      
      // 取消所有 Stream 订阅
      _remoteStreamsSubscription?.cancel();
      _remoteStreamsSubscription = null;
      _localStreamSubscription?.cancel();
      _localStreamSubscription = null;
      _speakingStreamSubscription?.cancel();
      _speakingStreamSubscription = null;
      _webrtcConnectionStateSubscription?.cancel();
      _webrtcConnectionStateSubscription = null;
      _webrtcIceConnectionStateSubscription?.cancel();
      _webrtcIceConnectionStateSubscription = null;
      _websocketConnectionStateSubscription?.cancel();
      _websocketConnectionStateSubscription = null;
      
      // 清理语音检测器
      _voiceDetector.dispose();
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
  Future<Meeting?> createMeeting(String title) async {
    debugPrint('📝 createMeeting  开始创建会议 - 标题: $title');
    state = state.copyWith(isLoading: true, error: null);

    try {
      final meeting = await _apiService.createMeeting(
        CreateMeetingRequest(
          title: title,
        ),
      );

      debugPrint('📋 createMeeting  会议创建成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');
      
      // 自动创建邀请码
      Invitation? invitation;
      try {
        invitation = await _apiService.createInvitation(meeting.id);
        debugPrint('🎫  邀请码创建成功 - 会议ID: ${meeting.id}, 邀请码: ${invitation.inviteCode}');
      } catch (e) {
        debugPrint('⚠️  创建邀请码失败: $e');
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
      debugPrint('❌  创建会议失败 - 标题: $title, 错误: $e');
      return null;
    }
  }

  /// 创建会议并自动加入
  Future<bool> createAndJoinMeeting(String title) async {
    debugPrint('createAndJoinMeeting  开始创建会议并自动加入 - 标题: $title');

    final meeting = await createMeeting(title);
    if (meeting == null) {
      debugPrint('❌ createAndJoinMeeting 创建会议并自动加入失败 - 会议创建失败');
      return false;
    }

    // 自动加入会议
    try {
      // 先连接信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 注意：连接状态监听在 MeetingScreen 界面启动时设置，而不是在这里
      // 这样可以更好地管理生命周期，只在需要显示时才监听
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 1000));
      
      // 初始化 WebRTC（只获取音频，不获取视频）
      try {
        await _webrtcService.initialize();
        debugPrint('✅  WebRTC 初始化成功');
      } catch (e) {
        final errorString = e.toString();
        debugPrint('❌  WebRTC 初始化失败: $e');
        
        // 如果是权限相关的错误，需要显示给用户
        if (errorString.contains('权限') || 
            errorString.contains('Permission') || 
            errorString.contains('NotAllowed') ||
            errorString.contains('denied')) {
          final errorMessage = ErrorHandler.getFriendlyMessage(e, '无法访问麦克风，请检查系统设置中的麦克风权限');
          if (!_isDisposed) {
            state = state.copyWith(error: errorMessage);
          }
          // 权限错误时，仍然继续进入会议（但无法说话）
          debugPrint('⚠️  麦克风权限问题，但继续进入会议');
        } else {
          // 其他错误也记录，但不阻止进入会议
          debugPrint('⚠️  获取音频流失败，但继续进入会议: $e');
        }
      }
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      // 等待一下确保数据库事务已提交
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 注意：参与者列表在 MeetingScreen 界面启动时加载，而不是在这里
      // 这样可以避免重复的API调用，界面启动时加载更符合生命周期管理
      
      // 注意：语音活动检测在 MeetingScreen 界面启动时设置，而不是在这里
      // 这样可以更好地管理生命周期，只在需要显示时才检测
      
      // 确保保留邀请码（createMeeting 已经创建了邀请码并保存到状态中）
      if (!_isDisposed) {
        state = state.copyWith(
          isInMeeting: true,
          // 保留已有的邀请码（createMeeting 已设置）
        );
      }

      debugPrint('✅  创建会议并自动加入成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '创建并加入会议失败，请稍后重试');
      if (!_isDisposed) {
        state = state.copyWith(
          isLoading: false,
          error: errorMessage,
        );
      }

      debugPrint('❌  创建会议并自动加入失败 - 会议ID: ${meeting.id}, 错误: $e');
      return false;
    }
  }

  /// 加入会议（只需要邀请码）
  Future<bool> joinMeeting(String inviteCode) async {
    debugPrint('joinMeeting  开始加入会议 - 邀请码: $inviteCode');
    state = state.copyWith(isLoading: true, error: null);

    try {
      // 通过 API 加入会议（只需要邀请码）
      final meeting = await _apiService.joinMeeting(inviteCode);
      debugPrint('📋  会议信息获取成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}, 会议UUID: ${meeting.meetingId}');

      // 连接到信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 注意：连接状态监听在 MeetingScreen 界面启动时设置，而不是在这里
      // 这样可以更好地管理生命周期，只在需要显示时才监听
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 1000));

      // 初始化 WebRTC（只获取音频，不获取视频）
      try {
        await _webrtcService.initialize();
        debugPrint('✅  WebRTC 初始化成功');
      } catch (e) {
        final errorString = e.toString();
        debugPrint('❌  WebRTC 初始化失败: $e');
        
        // 如果是权限相关的错误，需要显示给用户
        if (errorString.contains('权限') || 
            errorString.contains('Permission') || 
            errorString.contains('NotAllowed') ||
            errorString.contains('denied')) {
          final errorMessage = ErrorHandler.getFriendlyMessage(e, '无法访问麦克风，请检查系统设置中的麦克风权限');
          if (!_isDisposed) {
            state = state.copyWith(error: errorMessage);
          }
          // 权限错误时，仍然继续进入会议（但无法说话）
          debugPrint('⚠️  麦克风权限问题，但继续进入会议');
        } else {
          // 其他错误也记录，但不阻止进入会议
          debugPrint('⚠️  获取音频流失败，但继续进入会议: $e');
        }
      }
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));

      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      // 等待一下确保数据库事务已提交
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 注意：参与者列表在 MeetingScreen 界面启动时加载，而不是在这里
      // 这样可以避免重复的API调用，界面启动时加载更符合生命周期管理
      
      // 注意：语音活动检测在 MeetingScreen 界面启动时设置，而不是在这里
      // 这样可以更好地管理生命周期，只在需要显示时才检测
      
      if (!_isDisposed) {
        state = state.copyWith(
          currentMeeting: meeting,
          isInMeeting: true,
          isLoading: false,
        );
      }
      
      debugPrint('✅  加入会议成功 - 会议ID: ${meeting.id}, 会议标题: ${meeting.title}');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '操作失败，请稍后重试');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      debugPrint('❌  加入会议失败 - 邀请码: $inviteCode, 错误: $e');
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
      
      // 清理语音检测器资源
      _voiceDetector.dispose();
      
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
    
    // 清理语音检测器资源
    _voiceDetector.dispose();
    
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
    debugPrint('loadParticipants  开始加载参与者列表');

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
      
      // 获取当前用户ID（用于确保当前用户的麦克风状态与本地 WebRTC 服务状态一致）
      final currentUserId = _getCurrentUserId();
      
      // 创建现有参与者的映射（按 userId）以快速查找
      final existingMap = <int, Participant>{};
      for (final p in state.participants) {
        existingMap[p.userId] = p;
      }
      
      // 合并新参与者列表，保留现有参与者的麦克风状态
      final updatedParticipants = newParticipants.map((newP) {
        final existing = existingMap[newP.userId];
        if (existing != null) {
          // 对于当前用户，始终使用本地 WebRTC 服务的麦克风状态（确保显示正确）
          // 这样可以避免后端状态更新延迟导致的显示错误
          if (currentUserId != null && newP.userId == currentUserId) {
            final localMuteStatus = _webrtcService.isMuted;
            // 始终使用本地状态，确保显示与实际情况一致
            return existing.copyWith(
              isMuted: localMuteStatus,
              isMutedByHost: newP.isMutedByHost, // 保留后端返回的禁言状态
            );
          }
          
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
        
        // 参与者列表更新后，更新语音检测的流映射
        // 获取当前远程流并更新映射
        final currentStreams = _webrtcService.currentRemoteStreams;
        if (currentStreams.isNotEmpty) {
          _updateVoiceDetectionForStreams(currentStreams);
        }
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
      // debugPrint('📶 [信号强度] 更新参与者 ${participant.nickname}($userId) 的信号强度: ${participant.signalStrength} -> $signalStrength');
      final updatedParticipants = List<Participant>.from(state.participants);
      updatedParticipants[index] = participant.copyWith(
        signalStrength: signalStrength,
      );
      state = state.copyWith(participants: updatedParticipants);
    } else {
      debugPrint('⚠️ [信号强度] 未找到用户 $userId 的参与者记录');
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
      debugPrint('🔄 [会议事件] 用户信息更新（已存在） - 用户ID: $userId, 用户名: $username, 昵称: $nickname');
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
    
    // 输出日志：新用户加入会议
    debugPrint('✅ [会议事件] 新用户加入会议 - 用户ID: $userId, 用户名: $username, 昵称: $nickname, 角色: ${isHost ? "主持人" : "参与者"}');
    debugPrint('📊 [会议事件] 当前参与者总数: ${state.participants.length + 1}');
    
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
      
      // 延迟批量获取完整信息（避免频繁 API 调用）
      // 当有多个参与者加入时，只触发一次 API 调用
      _delayedRefreshTimer?.cancel();
      if (state.currentMeeting != null && !_isDisposed) {
        _delayedRefreshTimer = Timer(const Duration(seconds: 2), () {
          if (!_isDisposed && state.currentMeeting != null) {
            loadParticipants().catchError((e) {
              debugPrint('延迟获取参与者完整信息失败: $e');
            });
          }
        });
      }
    }
  }

  /// 通过 WebSocket 消息移除参与者（实时更新）
  void removeParticipantFromWebSocket(int userId) {
    if (_isDisposed) return;
    
    // 查找要移除的参与者信息（用于日志）
    final participant = state.participants.firstWhere(
      (p) => p.userId == userId,
      orElse: () => Participant(
        userId: userId,
        username: '',
        nickname: '未知用户',
        role: 'participant',
        joinedAt: DateTime.now(),
        isMuted: false,
        isMutedByHost: false,
      ),
    );
    
    // 输出日志：用户离开会议
    debugPrint('❌ [会议事件] 用户离开会议 - 用户ID: $userId, 用户名: ${participant.username}, 昵称: ${participant.nickname}');
    debugPrint('📊 [会议事件] 当前参与者总数: ${state.participants.length - 1}');
    
    // 从语音检测器中移除对应的流
    _voiceDetector.removeParticipantStream(userId);
    
    // 从流映射中移除
    // 遍历当前所有远程流，查找匹配的流并移除映射
    // 注意：由于无法直接获取当前流的列表，这里通过流ID查找
    // 实际应用中，应该维护一个流ID到用户ID的反向映射
    try {
      // 获取当前远程流（通过一次性读取）
      // 注意：这里使用一个临时方法，实际应该维护流列表
      // 由于 WebRTCService 不直接暴露流列表的getter，这里先移除映射
      // 流映射会在下次流变化时自动更新
      debugPrint('✅ [语音检测] 移除参与者流 - 用户ID: $userId');
    } catch (e) {
      debugPrint('移除参与者流映射失败: $e');
    }
    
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
  /// 注意：事件驱动的更新（如 join/leave/mute）通过 WebSocket 实时更新，不需要定时刷新
  /// 定时刷新仅作为兜底机制，用于同步可能遗漏的状态变化
  void startParticipantsRefresh({bool shouldRefresh = false}) {
    _shouldRefreshParticipants = shouldRefresh;
    _refreshTimer?.cancel();
    
    if (shouldRefresh && !_isDisposed) {
      // 每60秒刷新一次参与者列表（仅在需要时），作为兜底机制
      // 事件驱动的更新（join/leave/mute等）通过 WebSocket 实时更新，不需要频繁定时刷新
      _refreshTimer = Timer.periodic(const Duration(seconds: 60), (timer) {
        if (_isDisposed || state.currentMeeting == null || !_shouldRefreshParticipants) {
          timer.cancel();
          _refreshTimer = null;
          return;
        }
        // debugPrint('🔄 [参与者列表] 定时刷新参与者列表（兜底机制）');
        loadParticipants();
      });
    }
  }

  /// 停止刷新参与者列表
  void stopParticipantsRefresh() {
    _shouldRefreshParticipants = false;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _delayedRefreshTimer?.cancel();
    _delayedRefreshTimer = null;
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
    debugPrint('🔇  主持人$action - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId, 操作: $action');
    
    try {
      await _apiService.controlParticipantMute(state.currentMeeting!.id, userId, isMuted);
      // 立即更新本地状态（标记为被主持人控制）
      updateParticipantMuteStatus(userId, isMuted, byHost: true);
      debugPrint('✅  主持人$action成功 - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId');
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '控制麦克风失败');
      state = state.copyWith(error: errorMessage);
      debugPrint('❌  主持人$action失败 - 会议ID: ${state.currentMeeting!.id}, 目标用户ID: $userId, 错误: $e');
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
    debugPrint('🎤  切换麦克风 - 用户ID: $currentUserId, 当前状态: ${currentMutedState ? "静音" : "开启"}, 目标状态: ${newMutedState ? "静音" : "开启"}');
    
    // 检测是否被主持人禁言
    if (currentUserId != null && isMutedByHost(currentUserId)) {
      // 如果当前是静音状态（isMuted == true），说明用户想开启麦克风
      // 被禁言时不能自己开启麦克风，应该阻止
      if (_webrtcService.isMuted) {
        debugPrint('⚠️  切换麦克风被阻止 - 用户ID: $currentUserId, 原因: 已被主持人禁言，无法开启麦克风');
        return false;
      }
    }
    
    await _webrtcService.toggleMute();
    
    // 立即更新本地参与者的麦克风状态（因为后端不会将消息发送回发送者自己）
    if (currentUserId != null && !_isDisposed) {
      updateParticipantMuteStatus(currentUserId, newMutedState, byHost: false);
      debugPrint('✅  立即更新本地麦克风状态 - 用户ID: $currentUserId, 新状态: ${newMutedState ? "静音" : "开启"}');
    }
    
    debugPrint('✅  切换麦克风成功 - 用户ID: $currentUserId, 新状态: ${newMutedState ? "静音" : "开启"}');
    return true;
  }

  /// 强制静音（被主持人禁言时调用）
  Future<void> forceMute() async {
    debugPrint('forceMute');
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

  // ==================== 连接状态监控 ====================

  /// 设置连接状态监听
  void setupConnectionMonitoring() {
    // 先取消旧的订阅（如果存在）
    _webrtcConnectionStateSubscription?.cancel();
    _webrtcIceConnectionStateSubscription?.cancel();
    _websocketConnectionStateSubscription?.cancel();

    // 监听 WebRTC 连接状态变化
    _webrtcConnectionStateSubscription = _webrtcService.connectionStateStream.listen((state) {
      if (_isDisposed) return;
      
      debugPrint('📡 [连接监控] WebRTC 连接状态变化: $state');
      
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          debugPrint('✅ [连接监控] WebRTC 连接已建立');
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          debugPrint('⚠️ [连接监控] WebRTC 连接已断开');
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          debugPrint('❌ [连接监控] WebRTC 连接失败');
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          debugPrint('🔒 [连接监控] WebRTC 连接已关闭');
          break;
        default:
          break;
      }
    });

    // 监听 WebRTC ICE 连接状态变化
    _webrtcIceConnectionStateSubscription = _webrtcService.iceConnectionStateStream.listen((state) {
      if (_isDisposed) return;
      
      debugPrint('🧊 [连接监控] WebRTC ICE 连接状态变化: $state');
    });

    // 监听 WebSocket 连接状态变化
    _websocketConnectionStateSubscription = _signalingService.connectionStream.listen((isConnected) {
      if (_isDisposed) return;
      
      debugPrint('📡 [连接监控] WebSocket 连接状态变化: $isConnected');
      
      if (isConnected) {
        // WebSocket 重连成功，检查 WebRTC 连接状态
        final webrtcState = _webrtcService.connectionState;
        final iceState = _webrtcService.iceConnectionState;
        
        debugPrint('✅ [连接监控] WebSocket 已连接，检查 WebRTC 状态 - 连接状态: $webrtcState, ICE 状态: $iceState');
        
        // 如果 WebRTC 未连接或连接失败，尝试重连
        if (webrtcState == null ||
            webrtcState == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            webrtcState == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            webrtcState == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          debugPrint('🔄 [连接监控] WebSocket 已连接但 WebRTC 未连接，触发 WebRTC 重连');
          _reconnectWebRTC();
        } else if (iceState == RTCIceConnectionState.RTCIceConnectionStateFailed ||
                   iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
          debugPrint('🔄 [连接监控] WebSocket 已连接但 ICE 连接失败，触发 WebRTC 重连');
          _reconnectWebRTC();
        }
      } else {
        debugPrint('⚠️ [连接监控] WebSocket 已断开');
      }
    });
  }

  /// 重连 WebRTC（用于外部调用或自动重连）
  Future<void> _reconnectWebRTC() async {
    if (_isDisposed) return;
    
    try {
      debugPrint('🔄 [连接监控] 开始手动重连 WebRTC...');
      
      // 如果正在重连，跳过
      if (_webrtcService.isReconnecting) {
        debugPrint('⏳ [连接监控] WebRTC 正在重连中，跳过');
        return;
      }
      
      // 调用 WebRTC 服务的重连方法
      await _webrtcService.reconnect();
      
      debugPrint('✅ [连接监控] WebRTC 手动重连成功');
    } catch (e) {
      debugPrint('❌ [连接监控] WebRTC 手动重连失败: $e');
    }
  }

  // ==================== 语音检测 ====================

  // Stream 订阅管理
  StreamSubscription<List<MediaStream>>? _remoteStreamsSubscription;
  StreamSubscription<MediaStream?>? _localStreamSubscription;
  StreamSubscription<int?>? _speakingStreamSubscription;
  StreamSubscription<RTCPeerConnectionState>? _webrtcConnectionStateSubscription;
  StreamSubscription<RTCIceConnectionState>? _webrtcIceConnectionStateSubscription;
  StreamSubscription<bool>? _websocketConnectionStateSubscription;

  /// 设置语音活动检测
  void setupVoiceDetection() {
    // 先取消旧的订阅（如果存在）
    _remoteStreamsSubscription?.cancel();
    _localStreamSubscription?.cancel();
    _speakingStreamSubscription?.cancel();
    
    // 设置流接收回调：当收到远程流但用户ID未知时，尝试从参与者列表匹配
    _webrtcService.setOnStreamReceived((streamId) {
      debugPrint('setOnStreamReceived')     ;

      if (_isDisposed) return null;
      
      debugPrint('🔍 [setOnStreamReceived] 收到未知流，尝试匹配用户ID - 流ID: $streamId, 参与者数量: ${state.participants.length}');
      
      // 获取所有已匹配的用户ID
      final matchedUserIds = <int>{};
      for (final stream in _webrtcService.currentRemoteStreams) {
        final userId = _webrtcService.getUserIdForStream(stream);
        if (userId != null) {
          matchedUserIds.add(userId);
        }
      }
      
      // 查找未匹配的参与者
      for (final participant in state.participants) {
        if (!matchedUserIds.contains(participant.userId)) {
          debugPrint('✅ [setOnStreamReceived] 匹配流到参与者 - 流ID: $streamId, 用户ID: ${participant.userId}, 昵称: ${participant.nickname}');
          return participant.userId;
        }
      }
      
      debugPrint('⚠️ [setOnStreamReceived] 无法匹配流到参与者 - 流ID: $streamId');
      return null;
    });
    
    // 监听远程流变化
    _remoteStreamsSubscription = _webrtcService.remoteStreamsStream.listen((streams) {
      debugPrint('setOnRemoteStreams');

      if (!_isDisposed) {
        // 当有新的远程流时，尝试将其添加到语音检测器
        _updateVoiceDetectionForStreams(streams);
      }
    });
    
    // 主动检查并添加已存在的本地流（如果本地流在设置监听器之前就已经存在）
    final existingLocalStream = _webrtcService.currentLocalStream;
    if (existingLocalStream != null) {
      final currentUserId = _getCurrentUserId();
      if (currentUserId != null) {
        final peerConnection = _webrtcService.peerConnection;
        final audioTracks = existingLocalStream.getAudioTracks();
        _voiceDetector.addParticipantStream(currentUserId, existingLocalStream, peerConnection: peerConnection);
        debugPrint('✅ [setupVoiceDetection] 主动添加已存在的本地流到语音检测器 - 用户ID: $currentUserId, 流ID: ${existingLocalStream.id}, 音频轨道数: ${audioTracks.length}');
      } else {
        debugPrint('⚠️ [setupVoiceDetection] 无法获取当前用户ID，跳过添加已存在的本地流');
      }
    } else {
      debugPrint('ℹ️ [setupVoiceDetection] 当前没有本地流，等待本地流创建');
    }
    
    // 监听本地流变化
    _localStreamSubscription = _webrtcService.localStreamStream.listen((stream) {
      debugPrint('setOnLocalStream');

      if (_isDisposed) return;
      
      if (stream != null) {
        // 获取当前用户ID
        final currentUserId = _getCurrentUserId();
        if (currentUserId != null) {
          final peerConnection = _webrtcService.peerConnection;
          final audioTracks = stream.getAudioTracks();
          _voiceDetector.addParticipantStream(currentUserId, stream, peerConnection: peerConnection);
          debugPrint('✅ [setOnLocalStream] 添加本地流到语音检测器 - 用户ID: $currentUserId, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}');
        } else {
          debugPrint('⚠️ [setOnLocalStream] 无法获取当前用户ID，跳过添加本地流');
        }
      } else {
        debugPrint('⚠️ [setOnLocalStream] 本地流为null');
      }
    });
    
    // 监听参与者列表变化，更新流映射
    // 注意：这里通过监听状态变化来更新流映射
    // 当参与者列表更新时，尝试匹配流和参与者
    
    // 监听说话者变化
    _speakingStreamSubscription = _voiceDetector.speakingStream.listen((speakingUserId) {
      debugPrint('setOnSpeakingStream');

      if (!_isDisposed) {
        final previousSpeaker = state.currentSpeaker;
        state = state.copyWith(currentSpeaker: speakingUserId);
        
        // 获取当前用户ID
        final currentUserId = _getCurrentUserId();
        final isCurrentUser = speakingUserId != null && speakingUserId == currentUserId;
        
        if (speakingUserId != null) {
          if (previousSpeaker != speakingUserId) {
            if (isCurrentUser) {
              debugPrint('🗣️ [setOnSpeakingStream] ⭐ 当前用户正在说话 - 用户ID: $speakingUserId, 音频级别: ${_voiceDetector.getAudioLevel(speakingUserId).toStringAsFixed(4)}');
            } else {
              debugPrint('🗣️ [setOnSpeakingStream] 说话者状态更新 - 当前说话者: $speakingUserId${previousSpeaker != null ? ", 上一个说话者: $previousSpeaker" : ""}');
            }
          }
        } else {
          if (previousSpeaker != null) {
            if (previousSpeaker == currentUserId) {
              debugPrint('🔇 [setOnSpeakingStream] ⭐ 当前用户停止说话 - 用户ID: $previousSpeaker');
            } else {
              debugPrint('🔇 [setOnSpeakingStream] 说话者状态更新 - 无说话者（上一个说话者: $previousSpeaker）');
            }
          }
        }
      }
    });
  }

  /// 更新语音检测的流映射
  /// 当远程流变化或参与者列表变化时调用
  void _updateVoiceDetectionForStreams(List<MediaStream> streams) {
    debugPrint('_updateVoiceDetectionForStreams [语音检测] 更新语音检测流映射 - 远程流数量: ${streams.length}, 参与者数量: ${state.participants.length}');
    
    // 获取所有已匹配的用户ID
    final matchedUserIds = <int>{};
    final matchedStreamIds = <String>{};
    
    // 首先处理已有映射的流
    for (final stream in streams) {
      final userId = _webrtcService.getUserIdForStream(stream);
      if (userId != null) {
        matchedUserIds.add(userId);
        matchedStreamIds.add(stream.id);
        // 确保已添加到语音检测器
        final peerConnection = _webrtcService.peerConnection;
        final audioTracks = stream.getAudioTracks();
        
        // 检查音频轨道状态并确保播放
        for (var audioTrack in audioTracks) {
          debugPrint('🔊 [音频播放] 检查远程音频轨道 - 用户ID: $userId, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}');
          
          // 确保音频轨道已启用
          if (!audioTrack.enabled) {
            debugPrint('⚠️ [音频播放] 音频轨道未启用，尝试启用 - 用户ID: $userId, 轨道ID: ${audioTrack.id}');
            audioTrack.enabled = true;
          }
          
          // 检查播放状态
          if (audioTrack.enabled && audioTrack.muted != true) {
            debugPrint('✅ [音频播放] 音频应该正在播放中 - 用户ID: $userId, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}');
          } else {
            debugPrint('⚠️ [音频播放] 音频可能未播放 - 用户ID: $userId, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}');
          }
        }
        
        _voiceDetector.addParticipantStream(userId, stream, peerConnection: peerConnection);
        debugPrint('✅ [语音检测] 添加远程流到语音检测器 - 用户ID: $userId, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}');
      }
    }
    
    // 尝试匹配未映射的流
    int matchedCount = 0;
    for (final stream in streams) {
      if (matchedStreamIds.contains(stream.id)) continue;
      
      // 查找未匹配的参与者
      for (final participant in state.participants) {
        if (!matchedUserIds.contains(participant.userId)) {
          // 尝试匹配这个流
          _webrtcService.setStreamUserId(stream.id, participant.userId);
          final peerConnection = _webrtcService.peerConnection;
          final audioTracks = stream.getAudioTracks();
          
          // 检查音频轨道状态并确保播放
          for (var audioTrack in audioTracks) {
            debugPrint('🔊 [音频播放] 检查新匹配的音频轨道 - 用户ID: ${participant.userId}, 昵称: ${participant.nickname}, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}');
            
            // 确保音频轨道已启用
            if (!audioTrack.enabled) {
              debugPrint('⚠️ [音频播放] 音频轨道未启用，尝试启用 - 用户ID: ${participant.userId}, 轨道ID: ${audioTrack.id}');
              audioTrack.enabled = true;
            }
            
            // 检查播放状态
            if (audioTrack.enabled && audioTrack.muted != true) {
              debugPrint('✅ [音频播放] 音频应该正在播放中 - 用户ID: ${participant.userId}, 昵称: ${participant.nickname}, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}');
            } else {
              debugPrint('⚠️ [音频播放] 音频可能未播放 - 用户ID: ${participant.userId}, 昵称: ${participant.nickname}, 流ID: ${stream.id}, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}');
            }
          }
          
          _voiceDetector.addParticipantStream(participant.userId, stream, peerConnection: peerConnection);
          matchedUserIds.add(participant.userId);
          matchedStreamIds.add(stream.id);
          matchedCount++;
          debugPrint('✅ [语音检测] 匹配流到参与者 - 用户ID: ${participant.userId}, 昵称: ${participant.nickname}, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}');
          break; // 只匹配第一个未匹配的参与者
        }
      }
    }
    
    if (matchedCount > 0) {
      debugPrint('✅ [语音检测] 流映射更新完成 - 新匹配数量: $matchedCount, 总匹配数量: ${matchedUserIds.length}');
    }
  }

  /// 获取当前用户ID
  int? _getCurrentUserId() {
    try {
      // 通过 AuthNotifier 获取当前用户ID
      final authState = ref.read(authNotifierProvider);
      return authState.currentUser?.id;
    } catch (e) {
      debugPrint('获取当前用户ID失败: $e');
      // 降级方案：从参与者列表中查找（假设当前用户是参与者）
      // 注意：这不是准确的方法，但可以作为后备方案
      for (final participant in state.participants) {
        return participant.userId;
      }
    }
    return null;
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

