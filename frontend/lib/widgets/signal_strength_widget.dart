import 'package:flutter/material.dart';

/// 信号强度显示组件
/// 显示0-4的信号强度，其中0=无信号，4=优秀
class SignalStrengthWidget extends StatelessWidget {
  final int? signalStrength; // 0-4，null表示无数据
  final double size; // 图标大小

  const SignalStrengthWidget({
    super.key,
    this.signalStrength,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    if (signalStrength == null) {
      // 无信号强度数据，显示检测中状态（使用半透明的信号图标）
      return Icon(
        Icons.signal_cellular_alt,
        size: size,
        color: Colors.grey[400],
      );
    }

    // 根据信号强度选择图标和颜色
    IconData icon;
    Color color;

    switch (signalStrength!) {
      case 0:
        // 无信号/很差
        icon = Icons.signal_wifi_off;
        color = Colors.red;
        break;
      case 1:
        // 差 - 使用信号条图标
        icon = Icons.signal_cellular_alt;
        color = Colors.orange;
        break;
      case 2:
        // 一般
        icon = Icons.signal_cellular_alt;
        color = Colors.yellow[700]!;
        break;
      case 3:
        // 良好
        icon = Icons.signal_cellular_alt;
        color = Colors.lightGreen;
        break;
      case 4:
        // 优秀
        icon = Icons.signal_cellular_alt;
        color = Colors.green;
        break;
      default:
        // 超出范围，显示为无数据
        icon = Icons.signal_wifi_off;
        color = Colors.grey;
    }

    return Icon(
      icon,
      size: size,
      color: color,
    );
  }
}

