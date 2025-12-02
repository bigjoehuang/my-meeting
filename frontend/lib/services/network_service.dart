import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// 网络状态服务
/// 负责检测网络连接状态
class NetworkService {
  final Connectivity _connectivity = Connectivity();
  final _connectionController = StreamController<bool>.broadcast();
  
  Stream<bool> get connectionStream => _connectionController.stream;
  bool _isConnected = true;
  StreamSubscription<ConnectivityResult>? _subscription;

  NetworkService() {
    _init();
  }

  /// 初始化网络状态监听
  Future<void> _init() async {
    // 检查初始连接状态
    final result = await _connectivity.checkConnectivity();
    _isConnected = _hasConnection([result]);
    _connectionController.add(_isConnected);

    // 监听连接状态变化
    _subscription = _connectivity.onConnectivityChanged.listen((ConnectivityResult result) {
      final wasConnected = _isConnected;
      _isConnected = _hasConnection([result]);
      
      if (wasConnected != _isConnected) {
        debugPrint('网络状态变化: ${_isConnected ? "已连接" : "已断开"}');
        _connectionController.add(_isConnected);
      }
    });
  }

  /// 检查是否有有效连接
  bool _hasConnection(List<ConnectivityResult> results) {
    // 如果没有任何连接，返回false
    if (results.isEmpty) {
      return false;
    }
    
    // 如果有任何类型的连接（wifi、移动数据、以太网），返回true
    return results.any((result) => 
      result != ConnectivityResult.none
    );
  }

  /// 当前是否已连接
  bool get isConnected => _isConnected;

  /// 检查当前连接状态
  Future<bool> checkConnection() async {
    final result = await _connectivity.checkConnectivity();
    _isConnected = _hasConnection([result]);
    _connectionController.add(_isConnected);
    return _isConnected;
  }

  /// 清理资源
  void dispose() {
    _subscription?.cancel();
    _connectionController.close();
  }
}

