import 'package:flutter/material.dart';

/// 等待界面（独立的 Widget，避免频繁重建）
class WaitingView extends StatelessWidget {
  const WaitingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text(
            '等待其他参与者加入...',
            style: TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }
}








