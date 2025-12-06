import 'package:flutter/foundation.dart';
import '../../models/meeting.dart';
import '../../services/api_service.dart';
import '../../utils/error_handler.dart';
import 'participant_manager.dart';

/// 主持人控制混入
/// 提供主持人专用功能（禁言、移除、转交）
mixin HostControlsMixin on ChangeNotifier, ParticipantManagerMixin {
  // 当前会议（需要由主类提供）
  @override
  Meeting? get currentMeeting;

  // API服务（需要由主类提供）
  @override
  ApiService get apiService;

  // 错误处理（需要由主类提供）
  void setError(String? error);

  /// 控制参与者的麦克风（仅主持人）
  Future<bool> controlParticipantMute(int userId, bool isMuted) async {
    if (currentMeeting == null) {
      return false;
    }

    final action = isMuted ? '禁言' : '解除禁言';
    debugPrint('🔇 [用户操作] 主持人$action - 会议ID: ${currentMeeting!.id}, 目标用户ID: $userId, 操作: $action');
    
    try {
      await apiService.controlParticipantMute(currentMeeting!.id, userId, isMuted);
      // 立即更新本地状态（标记为被主持人控制）
      updateParticipantMuteStatus(userId, isMuted, byHost: true);
      debugPrint('✅ [用户操作] 主持人$action成功 - 会议ID: ${currentMeeting!.id}, 目标用户ID: $userId');
      return true;
    } catch (e) {
      setError(ErrorHandler.getFriendlyMessage(e, '控制麦克风失败'));
      debugPrint('❌ [用户操作] 主持人$action失败 - 会议ID: ${currentMeeting!.id}, 目标用户ID: $userId, 错误: $e');
      notifyListeners();
      return false;
    }
  }

  /// 移除参会者（仅主持人）
  Future<bool> removeParticipant(int userId) async {
    if (currentMeeting == null) {
      return false;
    }

    try {
      await apiService.removeParticipant(currentMeeting!.id, userId);
      // 立即从本地列表中移除
      removeParticipantFromWebSocket(userId);
      return true;
    } catch (e) {
      setError(ErrorHandler.getFriendlyMessage(e, '移除参会者失败'));
      notifyListeners();
      return false;
    }
  }

  /// 转交主持人身份（仅当前主持人）
  /// 注意：此方法需要更新主类的 _currentMeeting，所以需要在主类中实现
  Future<bool> transferHost(int newHostUserId) async {
    if (currentMeeting == null) {
      return false;
    }

    try {
      await apiService.transferHost(currentMeeting!.id, newHostUserId);
      // 更新参与者角色：原主持人变为participant，新主持人变为host
      final oldHostUserId = currentMeeting!.hostUserId;
      updateParticipantRole(oldHostUserId, 'participant');
      updateParticipantRole(newHostUserId, 'host');
      notifyListeners();
      return true;
    } catch (e) {
      setError(ErrorHandler.getFriendlyMessage(e, '转交主持人身份失败'));
      notifyListeners();
      return false;
    }
  }
}

