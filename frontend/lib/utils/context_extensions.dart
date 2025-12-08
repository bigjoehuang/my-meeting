import 'package:flutter/material.dart';

/// BuildContext 安全检查扩展
/// 提供统一的 context 安全检查方法，简化 mounted 检查逻辑
extension BuildContextSafetyExtension on BuildContext {
  /// 检查 context 是否安全可用
  /// 
  /// 等价于 mounted
  bool get isSafe => mounted;

  /// 安全执行回调
  /// 
  /// [callback] 要执行的回调函数
  /// 
  /// 只有在 context mounted 时才执行回调
  void safeCall(VoidCallback callback) {
    if (mounted) {
      callback();
    }
  }

  /// 安全获取值
  /// 
  /// [getter] 获取值的函数
  /// 
  /// 只有在 context mounted 时才执行 getter 并返回值，否则返回 null
  T? safeGet<T>(T Function() getter) {
    if (!mounted) {
      return null;
    }
    try {
      return getter();
    } catch (e) {
      return null;
    }
  }

  /// 安全执行异步操作后的回调
  /// 
  /// [callback] 要执行的回调函数
  /// 
  /// 检查 mounted 和 context.mounted，只有在都有效时才执行回调
  void safeCallAfterAsync(VoidCallback callback) {
    if (mounted) {
      // 使用 WidgetsBinding 确保在下一帧执行，此时 context 应该已经稳定
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          callback();
        }
      });
    }
  }

  /// 检查是否可以安全使用 context
  /// 
  /// 返回 true 表示可以安全使用，false 表示不应使用
  bool get canUse => mounted;
}








