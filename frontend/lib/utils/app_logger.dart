import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

/// 应用日志工具类
/// 统一管理日志输出，自动添加时间戳和线程ID
class AppLogger {
  /// 时间格式化器
  static final DateFormat _timeFormatter = DateFormat('HH:mm:ss.SSS');

  /// 获取当前时间戳字符串
  static String _getTimestamp() {
    return _timeFormatter.format(DateTime.now());
  }

  /// 获取当前线程/Isolate ID
  /// 在 Dart 中，使用 Isolate.current.hashCode 作为标识符
  static String _getThreadId() {
    try {
      // 获取当前 Isolate 的 hashCode 作为线程标识
      final isolateId = Isolate.current.hashCode;
      // 转换为16进制，更易读
      return isolateId.toRadixString(16).toUpperCase().padLeft(8, '0');
    } catch (e) {
      // 如果获取失败，返回默认值
      return 'MAIN';
    }
  }

  /// 格式化日志消息（添加时间戳和线程ID）
  static String _formatMessage(String message) {
    final timestamp = _getTimestamp();
    final threadId = _getThreadId();
    return '[$timestamp][Thread:$threadId] $message';
  }

  /// 输出调试日志
  /// 
  /// [message] 日志消息
  /// [tag] 可选的标签（用于分类）
  static void debug(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage(formattedMessage));
  }

  /// 输出信息日志
  static void info(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage(formattedMessage));
  }

  /// 输出警告日志
  static void warning(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('⚠️ $formattedMessage'));
  }

  /// 输出错误日志
  static void error(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('❌ $formattedMessage'));
    
    if (error != null) {
      debugPrint(_formatMessage('   错误详情: $error'));
    }
    
    if (stackTrace != null) {
      debugPrint(_formatMessage('   堆栈跟踪: $stackTrace'));
    }
  }

  /// 输出成功日志
  static void success(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('✅ $formattedMessage'));
  }

  /// 输出请求日志
  static void request(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('📤 $formattedMessage'));
  }

  /// 输出响应日志
  static void response(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('📥 $formattedMessage'));
  }

  /// 输出用户操作日志
  static void userAction(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('🚀 $formattedMessage'));
  }

  /// 输出音频相关日志
  static void audio(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('🎤 $formattedMessage'));
  }

  /// 输出视频相关日志
  static void video(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('📹 $formattedMessage'));
  }

  /// 输出 WebRTC 相关日志
  static void webrtc(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('📡 $formattedMessage'));
  }

  /// 输出网络相关日志
  static void network(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('🌐 $formattedMessage'));
  }

  /// 输出数据库相关日志
  static void database(String message, {String? tag}) {
    final formattedMessage = tag != null 
        ? '[$tag] $message'
        : message;
    debugPrint(_formatMessage('💾 $formattedMessage'));
  }

  /// 输出分隔线（用于区分不同的日志块）
  static void separator({String? label}) {
    final labelText = label != null ? ' $label ' : '';
    debugPrint(_formatMessage('═══════════════════════════════════════$labelText═══════════════════════════════════════'));
  }
}



