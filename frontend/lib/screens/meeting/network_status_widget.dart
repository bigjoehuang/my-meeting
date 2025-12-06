import 'package:flutter/material.dart';
import '../../services/network_service.dart';
import '../../utils/context_extensions.dart';
import '../../utils/error_handler_extensions.dart';

/// 网络状态指示器组件
/// 负责显示网络连接状态和监听网络状态变化
class NetworkStatusWidget extends StatefulWidget {
  final ValueChanged<bool>? onNetworkStatusChanged;

  const NetworkStatusWidget({super.key, this.onNetworkStatusChanged});

  @override
  State<NetworkStatusWidget> createState() => _NetworkStatusWidgetState();
}

class _NetworkStatusWidgetState extends State<NetworkStatusWidget> {
  NetworkService? _networkService;
  bool _isNetworkConnected = true;

  @override
  void initState() {
    super.initState();
    _setupNetworkListener();
  }

  /// 设置网络状态监听
  void _setupNetworkListener() {
    _networkService = NetworkService();
    _isNetworkConnected = _networkService!.isConnected;

    _networkService!.connectionStream.listen((isConnected) {
      if (mounted) {
        setState(() {
          _isNetworkConnected = isConnected;
        });

        // 通知父组件网络状态变化
        widget.onNetworkStatusChanged?.call(isConnected);

        if (!isConnected) {
          // 网络断开时显示提示
          if (context.canUse) {
            context.showWarning('网络连接已断开，正在尝试重连...');
          }
        } else {
          // 网络恢复时显示提示
          if (context.canUse) {
            context.showSuccess('网络连接已恢复');
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _networkService?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isNetworkConnected) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          color: Colors.orange,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off, color: Colors.white, size: 16),
              SizedBox(width: 8),
              Text(
                '网络连接已断开',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 获取网络连接状态（供外部使用）
  bool get isNetworkConnected => _isNetworkConnected;
}

