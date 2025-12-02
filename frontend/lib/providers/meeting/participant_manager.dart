import 'package:flutter/foundation.dart';
import '../../models/meeting.dart';
import '../../services/api_service.dart';

/// 参与者管理器混入
/// 提供参与者列表管理功能
mixin ParticipantManagerMixin on ChangeNotifier {
  // 参与者列表
  List<Participant> _participants = [];
  List<Participant> get participants => _participants;

  // 当前会议（需要由主类提供）
  Meeting? get currentMeeting;

  // API服务（需要由主类提供）
  ApiService get apiService;

  // 离开会议方法（需要由主类提供）
  Future<void> leaveMeeting();

  // 更新会议信息方法（需要由主类提供）
  void updateMeeting(Meeting meeting);

  /// 获取参与者列表
  Future<void> loadParticipants() async {
    if (currentMeeting == null) {
      return;
    }

    try {
      // 同时检查会议状态
      final meeting = await apiService.getMeeting(currentMeeting!.id);
      
      // 如果会议已结束，自动退出
      if (!meeting.isActive) {
        debugPrint('会议已结束，自动退出');
        await leaveMeeting();
        return;
      }
      
      // 更新会议信息（包括状态）
      updateMeeting(meeting);
      
      final newParticipants = await apiService.getParticipants(currentMeeting!.id);
      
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
      debugPrint('会议ID: ${currentMeeting!.id}');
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
    final isHost = currentMeeting?.hostUserId == userId;
    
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
    if (currentMeeting != null) {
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
      if (currentMeeting != null && _shouldRefreshParticipants) {
        loadParticipants();
        _refreshParticipantsIfNeeded(); // 继续检查
      }
    });
  }

  /// 停止刷新参与者列表
  void stopParticipantsRefresh() {
    _shouldRefreshParticipants = false;
  }

  /// 设置参与者列表（供主类使用）
  void setParticipants(List<Participant> participants) {
    _participants = participants;
  }

  /// 清空参与者列表
  void clearParticipants() {
    _participants = [];
  }
}

