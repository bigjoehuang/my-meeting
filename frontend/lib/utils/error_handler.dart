import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 错误处理工具类
/// 负责将技术性错误转换为友好的用户提示
class ErrorHandler {
  /// 将异常转换为友好的错误消息
  /// [exception] 原始异常
  /// [defaultMessage] 默认错误消息
  /// 返回友好的错误消息，同时将详细错误记录到日志
  static String getFriendlyMessage(dynamic exception, String defaultMessage) {
    // 记录详细错误到日志
    _logError(exception);

    // 提取友好的错误消息
    String friendlyMessage = defaultMessage;

    if (exception is DioException) {
      friendlyMessage = _handleDioException(exception, defaultMessage);
    } else if (exception is Exception) {
      friendlyMessage = _handleException(exception, defaultMessage);
    } else if (exception is String) {
      friendlyMessage = _handleStringError(exception, defaultMessage);
    }

    return friendlyMessage;
  }

  /// 处理 DioException
  static String _handleDioException(DioException e, String defaultMessage) {
    // 记录详细错误信息到日志
    debugPrint('❌ DioException 详情:');
    debugPrint('  - 状态码: ${e.response?.statusCode}');
    debugPrint('  - 响应数据: ${e.response?.data}');
    debugPrint('  - 请求路径: ${e.requestOptions.path}');
    debugPrint('  - 请求方法: ${e.requestOptions.method}');
    debugPrint('  - 错误类型: ${e.type}');
    debugPrint('  - 错误消息: ${e.message}');
    if (e.response?.data != null) {
      debugPrint('  - 完整响应: ${e.response?.data}');
    }

    // 尝试从响应中提取友好的错误消息
    if (e.response?.data != null) {
      final errorData = e.response!.data;
      if (errorData is Map<String, dynamic>) {
        // 优先使用后端返回的 message
        final message = errorData['message'];
        if (message != null && message is String && message.isNotEmpty) {
          return message;
        }

        // 如果没有 message，尝试从 error 字段提取
        if (errorData['error'] != null) {
          final error = errorData['error'].toString();
          return _parseErrorString(error, defaultMessage);
        }
      }
    }

    // 根据状态码返回友好的错误消息
    switch (e.response?.statusCode) {
      case 400:
        return '请求参数错误，请检查输入';
      case 401:
        return '未授权，请重新登录';
      case 403:
        return '没有权限执行此操作';
      case 404:
        return '请求的资源不存在';
      case 500:
        return '服务器错误，请稍后重试';
      case 503:
        return '服务暂时不可用，请稍后重试';
      default:
        // 根据错误类型返回友好消息
        switch (e.type) {
          case DioExceptionType.connectionTimeout:
          case DioExceptionType.sendTimeout:
          case DioExceptionType.receiveTimeout:
            return '网络连接超时，请检查网络后重试';
          case DioExceptionType.badResponse:
            return defaultMessage;
          case DioExceptionType.cancel:
            return '请求已取消';
          case DioExceptionType.connectionError:
            return '无法连接到服务器，请检查服务器配置是否正确（设置页面可配置服务器地址）';
          default:
            return defaultMessage;
        }
    }
  }

  /// 处理普通 Exception
  static String _handleException(Exception e, String defaultMessage) {
    final message = e.toString().replaceFirst('Exception: ', '');

    // 如果已经是友好的中文消息，直接返回
    if (_isFriendlyMessage(message)) {
      return message;
    }

    // 尝试从消息中提取友好信息
    return _parseErrorString(message, defaultMessage);
  }

  /// 处理字符串错误
  static String _handleStringError(String error, String defaultMessage) {
    if (_isFriendlyMessage(error)) {
      return error;
    }
    return _parseErrorString(error, defaultMessage);
  }

  /// 解析错误字符串，提取友好消息
  static String _parseErrorString(String error, String defaultMessage) {
    final lowerError = error.toLowerCase();

    // 密码相关错误
    if (lowerError.contains('password') ||
        lowerError.contains('密码') ||
        lowerError.contains('invalid password')) {
      return '密码错误';
    }

    // 用户相关错误
    if (lowerError.contains('user not found') ||
        lowerError.contains('用户不存在') ||
        lowerError.contains('username')) {
      return '用户名不存在';
    }

    // 认证相关错误
    if (lowerError.contains('unauthorized') ||
        lowerError.contains('未授权') ||
        lowerError.contains('authorization')) {
      return '未授权，请重新登录';
    }

    // 网络相关错误
    if (lowerError.contains('network') ||
        lowerError.contains('网络') ||
        lowerError.contains('connection') ||
        lowerError.contains('连接')) {
      return '无法连接到服务器，请检查服务器配置是否正确（设置页面可配置服务器地址）';
    }

    // 超时错误
    if (lowerError.contains('timeout') || lowerError.contains('超时')) {
      return '请求超时，请稍后重试';
    }

    // 邀请码相关错误
    if (lowerError.contains('invitation') ||
        lowerError.contains('invite') ||
        lowerError.contains('邀请码') ||
        lowerError.contains('invalid invite code') ||
        lowerError.contains('invite code expired') ||
        lowerError.contains('invite code used')) {
      if (lowerError.contains('expired') || lowerError.contains('过期')) {
        return '邀请码已过期';
      } else if (lowerError.contains('used') || lowerError.contains('已使用')) {
        return '邀请码已被使用';
      } else if (lowerError.contains('invalid') || lowerError.contains('无效')) {
        return '邀请码无效，请检查后重试';
      }
      return '邀请码错误，请检查后重试';
    }

    // 如果无法解析，返回默认消息
    return defaultMessage;
  }

  /// 判断是否是友好的消息（不包含技术性错误信息）
  static bool _isFriendlyMessage(String message) {
    // 如果消息包含技术性错误标识，则不是友好消息
    final technicalIndicators = [
      'dioexception',
      'exception:',
      'error:',
      'stacktrace',
      'at ',
      'http',
      'statuscode',
      'bad response',
      'type \'',
      'is not a subtype',
    ];

    final lowerMessage = message.toLowerCase();
    for (final indicator in technicalIndicators) {
      if (lowerMessage.contains(indicator)) {
        return false;
      }
    }

    // 如果消息是中文且简短，可能是友好消息
    return message.length < 50 && !message.contains(':');
  }

  /// 记录错误到日志
  static void _logError(dynamic exception) {
    debugPrint('═══════════════════════════════════════');
    debugPrint('❌ 错误详情:');
    debugPrint('═══════════════════════════════════════');
    debugPrint('异常类型: ${exception.runtimeType}');
    debugPrint('异常内容: $exception');

    if (exception is DioException) {
      debugPrint('请求 URL: ${exception.requestOptions.uri}');
      debugPrint('请求方法: ${exception.requestOptions.method}');
      debugPrint('请求数据: ${exception.requestOptions.data}');
      debugPrint('响应状态码: ${exception.response?.statusCode}');
      debugPrint('响应数据: ${exception.response?.data}');
      debugPrint('错误类型: ${exception.type}');
    }

    debugPrint('═══════════════════════════════════════');
  }
}
