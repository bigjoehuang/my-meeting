import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Provider 扩展工具类
/// 提供安全的 Provider 获取方法，自动处理 context.mounted 检查
extension BuildContextProviderExtension on BuildContext {
  /// 安全获取 Provider
  /// 
  /// [T] Provider 类型
  /// [listen] 是否监听变化，默认为 false
  /// 
  /// 如果 context 未 mounted，会抛出 StateError
  T getProvider<T>({bool listen = false}) {
    if (!mounted) {
      throw StateError('Context is not mounted, cannot get provider $T');
    }
    return Provider.of<T>(this, listen: listen);
  }

  /// 安全获取 Provider，如果 context 未 mounted 则返回 null
  /// 
  /// [T] Provider 类型
  /// [listen] 是否监听变化，默认为 false
  /// 
  /// 如果 context 未 mounted，返回 null
  T? getProviderOrNull<T>({bool listen = false}) {
    if (!mounted) {
      return null;
    }
    try {
      return Provider.of<T>(this, listen: listen);
    } catch (e) {
      return null;
    }
  }

  /// 安全读取 Provider（只读，不监听）
  /// 
  /// [T] Provider 类型
  /// 
  /// 等价于 getProvider<T>(listen: false)
  T read<T>() {
    return getProvider<T>(listen: false);
  }

  /// 安全监听 Provider 变化
  /// 
  /// [T] Provider 类型
  /// 
  /// 等价于 getProvider<T>(listen: true)
  T watch<T>() {
    return getProvider<T>(listen: true);
  }
}

