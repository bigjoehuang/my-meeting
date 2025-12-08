import 'package:flutter/material.dart';
import 'error_display.dart';
import 'error_handler.dart';

/// 错误处理扩展工具类
/// 统一错误处理模式，简化错误显示逻辑
extension ErrorHandlerExtension on BuildContext {
  /// 显示错误信息（自动处理友好消息转换）
  /// 
  /// [error] 错误对象（可以是 Exception、String 等）
  /// [defaultMessage] 默认错误信息
  /// [duration] 显示时长
  void showError(
    dynamic error, {
    String defaultMessage = '操作失败',
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!mounted) return;

    final friendlyMessage = ErrorHandler.getFriendlyMessage(error, defaultMessage);
    ErrorDisplay.showSimpleError(this, friendlyMessage, duration: duration);
  }

  /// 显示成功信息
  /// 
  /// [message] 成功信息
  /// [duration] 显示时长
  void showSuccess(
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!mounted) return;
    ErrorDisplay.showSuccess(this, message, duration: duration);
  }

  /// 显示警告信息
  /// 
  /// [message] 警告信息
  /// [duration] 显示时长
  void showWarning(
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!mounted) return;
    ErrorDisplay.showWarning(this, message, duration: duration);
  }

  /// 显示信息提示
  /// 
  /// [message] 信息内容
  /// [duration] 显示时长
  void showInfo(
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!mounted) return;
    ErrorDisplay.showInfo(this, message, duration: duration);
  }

  /// 显示带操作按钮的错误信息
  /// 
  /// [error] 错误对象
  /// [defaultMessage] 默认错误信息
  /// [actionLabel] 操作按钮标签
  /// [onAction] 操作按钮回调
  /// [duration] 显示时长
  void showErrorWithAction(
    dynamic error, {
    String defaultMessage = '操作失败',
    String actionLabel = '重试',
    required VoidCallback onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!mounted) return;

    final friendlyMessage = ErrorHandler.getFriendlyMessage(error, defaultMessage);
    ErrorDisplay.showErrorWithAction(
      this,
      friendlyMessage,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }
}








