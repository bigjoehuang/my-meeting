import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/meeting/meeting_notifier.dart';
import '../providers/auth/auth_notifier.dart';

// 条件导入：只在非 Web 平台导入 dart:io
import 'dart:io' if (dart.library.html) 'app_lifecycle_handler_stub.dart' as io;

/// 应用生命周期处理器
/// 负责在应用关闭时清理会议资源
class AppLifecycleHandler {
  static bool _isInitialized = false;
  static StreamSubscription? _signalSubscription;

  /// 初始化应用生命周期处理器
  /// 监听系统信号（如 Ctrl+C）和应用生命周期变化
  static void initialize(WidgetRef ref) {
    if (_isInitialized) return;
    _isInitialized = true;

    // 只在非 Web 平台上监听信号（Web 平台不支持 ProcessSignal）
    if (!kIsWeb) {
      _setupSignalHandler(ref);
    }
  }

  /// 设置信号处理器（监听 Ctrl+C）
  static void _setupSignalHandler(WidgetRef ref) {
    // 只在非 Web 平台设置信号处理器
    if (kIsWeb) {
      return;
    }
    
    try {
      // 在非 Web 平台，io 是 dart:io
      // 使用动态类型避免编译时错误
      // ignore: undefined_class, undefined_getter, prefer_const_declarations
      final sigint = io.ProcessSignal.sigint;
      // 监听 SIGINT 信号（Ctrl+C）
      // ignore: undefined_method
      _signalSubscription = sigint.watch().listen((signal) async {
        debugPrint('🛑 [信号处理] 收到 SIGINT 信号，开始清理会议...');
        
        // 等待清理操作完成
        await _handleAppClosing(ref);
        
        debugPrint('✅ [信号处理] 清理完成，退出应用');
        // 清理完成后退出
        // ignore: undefined_function
        io.exit(0);
      });
      
      debugPrint('✅ [应用生命周期] 信号处理器已初始化');
    } catch (e) {
      debugPrint('⚠️ [应用生命周期] 无法设置信号处理器: $e');
      // 如果设置失败，不影响应用运行
    }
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

