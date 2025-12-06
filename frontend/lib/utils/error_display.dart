import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 统一的消息显示工具类（包含错误、成功、警告提示）
class ErrorDisplay {
  /// 显示错误信息（带查看详情功能）
  /// 
  /// [context] BuildContext
  /// [error] 错误信息
  /// [defaultMessage] 默认错误信息（当error为空时使用）
  /// [duration] SnackBar显示时长
  static void showError(
    BuildContext context,
    String? error, {
    String defaultMessage = '操作失败',
    Duration duration = const Duration(seconds: 5),
  }) {
    if (!context.mounted) return;

    final errorMessage = error ?? defaultMessage;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(errorMessage),
        backgroundColor: Colors.red,
        duration: duration,
        action: SnackBarAction(
          label: '查看详情',
          textColor: Colors.white,
          onPressed: () {
            _showErrorDetailDialog(context, errorMessage);
          },
        ),
      ),
    );
  }

  /// 显示简单的错误信息（不带查看详情）
  static void showSimpleError(
    BuildContext context,
    String? error, {
    String defaultMessage = '操作失败',
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? defaultMessage),
        backgroundColor: Colors.red,
        duration: duration,
      ),
    );
  }

  /// 显示成功信息
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: duration,
      ),
    );
  }

  /// 显示警告信息
  static void showWarning(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.orange,
        duration: duration,
      ),
    );
  }

  /// 显示信息提示（蓝色）
  static void showInfo(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.blue,
        duration: duration,
      ),
    );
  }

  /// 显示带操作按钮的错误信息
  static void showErrorWithAction(
    BuildContext context,
    String message, {
    String actionLabel = '重试',
    required VoidCallback onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: duration,
        action: SnackBarAction(
          label: actionLabel,
          textColor: Colors.white,
          onPressed: onAction,
        ),
      ),
    );
  }

  /// 显示错误详情对话框
  static void _showErrorDetailDialog(BuildContext context, String error) {
    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('错误详情'),
        content: SingleChildScrollView(
          child: SelectableText(
            error,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('复制'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: error));
              if (context.mounted) {
                Navigator.of(context).pop();
                showSuccess(context, '错误信息已复制到剪贴板', duration: const Duration(seconds: 1));
              }
            },
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

