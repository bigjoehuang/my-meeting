import 'package:flutter/material.dart';
import 'dart:async';
import '../utils/navigator_key.dart';

/// 全局错误处理中间件
/// 统一处理应用中的错误，提供友好的错误提示和错误恢复机制
class GlobalErrorHandler {
  static final GlobalErrorHandler _instance = GlobalErrorHandler._internal();
  factory GlobalErrorHandler() => _instance;
  GlobalErrorHandler._internal();

  // 错误流控制器
  final _errorController = StreamController<ErrorInfo>.broadcast();
  Stream<ErrorInfo> get errorStream => _errorController.stream;

  /// 处理错误
  void handleError(
    dynamic error,
    StackTrace? stackTrace, {
    String? context,
    bool showToUser = true,
    VoidCallback? onRetry,
  }) {
    // 记录错误日志
    _logError(error, stackTrace, context);

    // 创建错误信息
    final errorInfo = ErrorInfo(
      error: error,
      stackTrace: stackTrace,
      context: context,
      showToUser: showToUser,
      onRetry: onRetry,
      timestamp: DateTime.now(),
    );

    // 发送错误事件
    _errorController.add(errorInfo);

    // 如果是致命错误，可以在这里处理
    if (error is FlutterErrorDetails) {
      // Flutter框架错误
      _handleFlutterError(error);
    }
  }

  /// 处理Flutter框架错误
  void _handleFlutterError(FlutterErrorDetails details) {
    // 可以在这里添加特殊的Flutter错误处理逻辑
    debugPrint('Flutter错误: ${details.exception}');
    debugPrint('错误堆栈: ${details.stack}');
  }

  /// 记录错误日志
  void _logError(dynamic error, StackTrace? stackTrace, String? context) {
    debugPrint('❌ 错误发生${context != null ? " ($context)" : ""}:');
    debugPrint('  错误: $error');
    if (stackTrace != null) {
      debugPrint('  堆栈: $stackTrace');
    }
    
    // 在生产环境中，可以将错误发送到错误追踪服务（如Sentry）
    // if (kReleaseMode) {
    //   // 发送到错误追踪服务
    // }
  }

  /// 清理资源
  void dispose() {
    _errorController.close();
  }
}

/// 错误信息
class ErrorInfo {
  final dynamic error;
  final StackTrace? stackTrace;
  final String? context;
  final bool showToUser;
  final VoidCallback? onRetry;
  final DateTime timestamp;

  ErrorInfo({
    required this.error,
    this.stackTrace,
    this.context,
    this.showToUser = true,
    this.onRetry,
    required this.timestamp,
  });

  /// 获取友好的错误消息
  String get friendlyMessage {
    if (error is String) {
      return error as String;
    }
    if (error is Exception) {
      final message = error.toString().replaceFirst('Exception: ', '');
      // 如果已经是友好的中文消息，直接返回
      if (_isFriendlyMessage(message)) {
        return message;
      }
    }
    return '发生未知错误，请稍后重试';
  }

  /// 判断是否是友好的消息
  bool _isFriendlyMessage(String message) {
    // 简单的判断：如果包含中文字符，认为是友好消息
    return RegExp(r'[\u4e00-\u9fa5]').hasMatch(message);
  }
}

/// 全局错误处理Widget
/// 用于在应用顶层捕获错误并显示
class GlobalErrorHandlerWidget extends StatefulWidget {
  final Widget child;

  const GlobalErrorHandlerWidget({
    super.key,
    required this.child,
  });

  @override
  State<GlobalErrorHandlerWidget> createState() => _GlobalErrorHandlerWidgetState();
}

class _GlobalErrorHandlerWidgetState extends State<GlobalErrorHandlerWidget> {
  final GlobalErrorHandler _errorHandler = GlobalErrorHandler();
  StreamSubscription<ErrorInfo>? _errorSubscription;

  @override
  void initState() {
    super.initState();
    
    // 监听错误流
    _errorSubscription = _errorHandler.errorStream.listen((errorInfo) {
      if (errorInfo.showToUser && mounted) {
        _showErrorDialog(errorInfo);
      }
    });
  }

  @override
  void dispose() {
    _errorSubscription?.cancel();
    super.dispose();
  }

  /// 显示错误对话框
  void _showErrorDialog(ErrorInfo errorInfo) {
    // 使用全局NavigatorKey获取context，确保有MaterialApp上下文
    final navigatorContext = navigatorKey.currentContext;
    if (navigatorContext == null) {
      // 如果没有Navigator context，只打印错误，不显示对话框
      debugPrint('无法显示错误对话框：Navigator context不可用');
      return;
    }
    
    showDialog(
      context: navigatorContext,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text('发生错误'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorInfo.friendlyMessage),
            if (errorInfo.context != null) ...[
              const SizedBox(height: 8),
              Text(
                '位置: ${errorInfo.context}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        ),
        actions: [
          if (errorInfo.onRetry != null)
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                errorInfo.onRetry?.call();
              },
              child: const Text('重试'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

