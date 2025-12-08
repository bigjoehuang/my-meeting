import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/user.dart';

/// 头像组件
/// 支持显示网络头像、系统头像或默认头像
class AvatarWidget extends StatelessWidget {
  final String? avatarUrl;
  final String? nickname;
  final String? username;
  final int? userId;
  final double radius;
  final Color? backgroundColor;
  final bool showOnlineStatus;
  final bool isOnline;

  const AvatarWidget({
    super.key,
    this.avatarUrl,
    this.nickname,
    this.username,
    this.userId,
    this.radius = 20,
    this.backgroundColor,
    this.showOnlineStatus = false,
    this.isOnline = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget avatar;
    
    if (avatarUrl != null && avatarUrl!.isNotEmpty && avatarUrl!.startsWith('http')) {
      // 网络头像
      avatar = ClipOval(
        child: CachedNetworkImage(
          imageUrl: avatarUrl!,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          placeholder: (context, url) => _buildPlaceholder(),
          errorWidget: (context, url, error) => _buildPlaceholder(),
        ),
      );
    } else if (avatarUrl != null && avatarUrl!.isNotEmpty && !avatarUrl!.startsWith('http')) {
      // 系统头像（emoji）
      avatar = Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          color: backgroundColor ?? Colors.blue,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            avatarUrl!,
            style: TextStyle(fontSize: radius),
          ),
        ),
      );
    } else {
      // 默认头像
      avatar = _buildPlaceholder();
    }

    if (showOnlineStatus) {
      return Stack(
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: radius * 0.4,
              height: radius * 0.4,
              decoration: BoxDecoration(
                color: isOnline ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ],
      );
    }

    return avatar;
  }

  Widget _buildPlaceholder() {
    final displayName = nickname?.isNotEmpty == true
        ? nickname![0].toUpperCase()
        : username?.isNotEmpty == true
            ? username![0].toUpperCase()
            : userId != null
                ? SystemAvatars.getDefaultAvatar(userId!)
                : '?';

    // 如果是emoji，直接显示
    if (displayName.length == 1 && !displayName.contains(RegExp(r'[a-zA-Z0-9]'))) {
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          color: backgroundColor ?? Colors.blue,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            displayName,
            style: TextStyle(fontSize: radius),
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor ?? Colors.blue,
      child: Text(
        displayName,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.7,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}












