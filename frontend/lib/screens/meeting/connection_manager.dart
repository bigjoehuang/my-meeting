import 'dart:async';
import 'package:flutter/material.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../utils/context_extensions.dart';
import '../../utils/error_handler_extensions.dart';
import 'meeting_screen_utils.dart';

/// 连接管理器
/// 负责管理WebSocket连接状态、重连逻辑和音频连接恢复
class ConnectionManager {
  final BuildContext context;
  final VoidCallback? onConnectionChanged;
  final Future<void> Function(MeetingNotifier)? onRestoreAudioConnection;

  StreamSubscription<bool>? _connectionSubscription;
  bool _isConnected = true;

  ConnectionManager({
    required this.context,
    this.onConnectionChanged,
    this.onRestoreAudioConnection,
  });

  /// 获取连接状态
  bool get isConnected => _isConnected;

  /// 设置连接监听器
  void setupConnectionListener(MeetingNotifier meetingNotifier) {
    final signalingService = meetingNotifier.signalingService;

    // 监听 WebSocket 连接状态变化，确保在线列表实时更新
    _connectionSubscription = signalingService.connectionStream.listen((isConnected) {
      final wasConnected = _isConnected;
      _isConnected = isConnected;
      onConnectionChanged?.call();

      if (!isConnected) {
        // 连接断开时，刷新参与者列表（移除已断开的用户）
        meetingNotifier.loadParticipants().catchError((e) {
          debugPrint('连接断开后刷新参与者列表失败: $e');
        });
      } else if (wasConnected != isConnected) {
        // 连接建立时（重连后），全量刷新参与者列表和会议状态
        Future.delayed(const Duration(milliseconds: 500), () {
          if (!context.canUse) return;

          // 检查会议状态，如果已结束则自动退出
          meetingNotifier.checkMeetingStatus().then((isActive) {
            if (!isActive && context.canUse) {
              // 会议已结束，显示提示并退出
              context.showWarning('会议已结束，正在退出...');
              Future.delayed(const Duration(seconds: 1), () async {
                if (!context.canUse) return;

                await meetingNotifier.leaveMeeting();

                context.safeCall(() {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                });
              });
            } else {
              // 会议仍然活跃，刷新参与者列表和状态
              meetingNotifier.loadParticipants().catchError((e) {
                debugPrint('连接建立后刷新参与者列表失败: $e');
              });

              // 重连后恢复音频连接
              if (onRestoreAudioConnection != null) {
                onRestoreAudioConnection!(meetingNotifier).catchError((e) {
                  debugPrint('恢复音频连接失败: $e');
                });
              } else {
                MeetingScreenUtils.restoreAudioConnection(meetingNotifier).catchError((e) {
                  debugPrint('恢复音频连接失败: $e');
                });
              }
            }
          }).catchError((e) {
            debugPrint('检查会议状态失败: $e');
          });
        });
      }
    });
  }

  /// 检查会议状态
  Future<bool> checkMeetingStatus(MeetingNotifier meetingNotifier) async {
    try {
      return await meetingNotifier.checkMeetingStatus();
    } catch (e) {
      debugPrint('检查会议状态失败: $e');
      return true; // 如果检查失败，假设会议仍然活跃（避免误退出）
    }
  }

  /// 清理资源
  void dispose() {
    _connectionSubscription?.cancel();
  }
}

