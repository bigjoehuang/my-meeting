// Web 平台的 stub 文件
// 这个文件在 Web 平台上会被使用，提供空的实现

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';

/// Web 平台的应用生命周期处理器（简化版）
/// 在 Web 平台上，主要通过应用生命周期回调来处理清理
class AppLifecycleHandler {
  static bool _isInitialized = false;
  static StreamSubscription? _signalSubscription;

  /// 初始化应用生命周期处理器
  static void initialize(WidgetRef ref) {
    if (_isInitialized) return;
    _isInitialized = true;
    // Web 平台不支持信号处理，只通过生命周期回调处理
    debugPrint('✅ [应用生命周期] Web 平台生命周期处理器已初始化');
  }

  /// 处理应用关闭时的清理逻辑
  static Future<void> _handleAppClosing(WidgetRef ref) async {
    try {
      final meetingNotifier = ref.read(meetingNotifierProvider.notifier);
      final meetingState = ref.read(meetingNotifierProvider);
      final authState = ref.read(authNotifierProvider);
      
      // 检查是否有正在进行的会议
      if (meetingState.currentMeeting != null && meetingState.isInMeeting) {
        final currentUserId = authState.currentUser?.id;
        final isHost = currentUserId != null &&
            meetingState.currentMeeting!.hostUserId == currentUserId;
        
        debugPrint('🛑 [应用关闭] 检测到正在进行的会议，开始清理...');
        debugPrint('🛑 [应用关闭] 会议ID: ${meetingState.currentMeeting!.id}, 是否主持人: $isHost');
        
        // 如果是主持人，结束会议；否则离开会议
        if (isHost) {
          await meetingNotifier.endMeeting();
          debugPrint('✅ [应用关闭] 会议已结束');
        } else {
          await meetingNotifier.leaveMeeting();
          debugPrint('✅ [应用关闭] 已离开会议');
        }
      } else {
        debugPrint('ℹ️ [应用关闭] 没有正在进行的会议，无需清理');
      }
    } catch (e) {
      debugPrint('❌ [应用关闭] 清理会议时发生错误: $e');
      // 即使清理失败，也允许应用关闭
    }
  }

  /// 手动触发清理（用于应用生命周期回调）
  static Future<void> handleAppClosing(WidgetRef ref) async {
    await _handleAppClosing(ref);
  }

  /// 清理资源
  static void dispose() {
    _signalSubscription?.cancel();
    _signalSubscription = null;
    _isInitialized = false;
  }
}







