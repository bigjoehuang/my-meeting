import 'package:flutter/material.dart';
import '../../providers/meeting/meeting_notifier.dart';
import '../../utils/context_extensions.dart';
import '../../utils/error_handler_extensions.dart';

/// 会议界面工具类
class MeetingScreenUtils {
  /// 格式化时间（HH:mm）
  static String formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  /// 格式化日期时间
  static String formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  /// 格式化会议开始时间
  /// 如果是今天，只显示时间；如果是其他日期，显示完整日期时间
  static String formatStartTime(DateTime startTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(startTime.year, startTime.month, startTime.day);

    if (startDate == today) {
      // 今天：显示时间
      return '开始时间: ${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    } else {
      // 其他日期：显示日期和时间
      return '开始时间: ${startTime.year}-${startTime.month.toString().padLeft(2, '0')}-${startTime.day.toString().padLeft(2, '0')} ${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    }
  }

  /// 恢复音频连接（重连后调用）
  static Future<void> restoreAudioConnection(
    MeetingNotifier meetingNotifier, {
    BuildContext? context,
  }) async {
    try {
      final webrtcService = meetingNotifier.webrtcService;

      // 等待一下确保WebSocket连接稳定
      await Future.delayed(const Duration(milliseconds: 500));

      // 尝试重新初始化WebRTC连接（强制重新初始化）
      // 这会重新获取音频流并创建新的PeerConnection
      await webrtcService.initialize(forceReinitialize: true);

      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));

      // 重新创建并发送offer以恢复连接
      await webrtcService.createOffer();

      debugPrint('✅ 音频连接已恢复');

      if (context != null && context.canUse) {
        context.showSuccess('音频连接已恢复');
      }
    } catch (e) {
      debugPrint('⚠️ 恢复音频连接时出错: $e');
      // 静默失败，不影响会议继续
      // 用户仍然可以继续使用会议的其他功能（聊天等）
    }
  }
}



