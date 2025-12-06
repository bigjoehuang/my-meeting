import 'package:flutter/material.dart';

/// 统一的确认对话框工具类
class ConfirmDialog {
  /// 显示确认对话框
  /// 
  /// [context] BuildContext
  /// [title] 对话框标题
  /// [content] 对话框内容（可以是字符串或Widget）
  /// [confirmText] 确认按钮文本，默认为"确认"
  /// [cancelText] 取消按钮文本，默认为"取消"
  /// [confirmColor] 确认按钮颜色，默认为蓝色
  /// [isDangerous] 是否为危险操作（确认按钮显示为红色），默认为false
  /// 
  /// 返回 true 表示用户确认，false 表示用户取消
  static Future<bool> show({
    required BuildContext context,
    required String title,
    required dynamic content, // String 或 Widget
    String confirmText = '确认',
    String cancelText = '取消',
    Color? confirmColor,
    bool isDangerous = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: content is String
            ? Text(content)
            : content is Widget
                ? content
                : Text(content.toString()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelText),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: isDangerous
                  ? Colors.red
                  : confirmColor ?? Colors.blue,
            ),
            child: Text(confirmText),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  /// 显示离开会议确认对话框
  static Future<bool> showLeaveMeeting({
    required BuildContext context,
  }) {
    return show(
      context: context,
      title: '离开会议',
      content: '确定要离开会议吗？',
      confirmText: '离开',
      cancelText: '取消',
    );
  }

  /// 显示结束会议确认对话框
  static Future<bool> showEndMeeting({
    required BuildContext context,
  }) {
    return show(
      context: context,
      title: '结束会议',
      content: '确定要结束会议吗？结束后所有参与者将被移除。',
      confirmText: '结束会议',
      cancelText: '取消',
      isDangerous: true,
    );
  }

  /// 显示转交主持人确认对话框
  static Future<bool> showTransferHost({
    required BuildContext context,
    required String participantName,
  }) {
    return show(
      context: context,
      title: '转交主持人',
      content: '确定要将主持人身份转交给 $participantName 吗？\n\n转交后，您将失去主持人权限。',
      confirmText: '确认转交',
      cancelText: '取消',
      confirmColor: Colors.blue,
    );
  }

  /// 显示移除参与者确认对话框
  static Future<bool> showRemoveParticipant({
    required BuildContext context,
    required String participantName,
  }) {
    return show(
      context: context,
      title: '确认移除',
      content: '确定要移除 $participantName 吗？',
      confirmText: '移除',
      cancelText: '取消',
      isDangerous: true,
    );
  }

  /// 显示禁言参与者确认对话框
  static Future<bool> showMuteParticipant({
    required BuildContext context,
    required String participantName,
  }) {
    return show(
      context: context,
      title: '确认禁言',
      content: '确定要禁言 $participantName 吗？\n\n禁言后，该参与者将无法说话。',
      confirmText: '确认禁言',
      cancelText: '取消',
      isDangerous: false,
    );
  }

  /// 显示解除禁言确认对话框
  static Future<bool> showUnmuteParticipant({
    required BuildContext context,
    required String participantName,
  }) {
    return show(
      context: context,
      title: '确认解除禁言',
      content: '确定要解除 $participantName 的禁言吗？\n\n解除后，该参与者可以正常说话。',
      confirmText: '确认解除',
      cancelText: '取消',
      isDangerous: false,
    );
  }

  /// 显示离开当前会议确认对话框（用于创建/加入新会议时）
  static Future<bool> showLeaveCurrentMeeting({
    required BuildContext context,
    required String currentMeetingTitle,
    String action = '操作',
  }) {
    return show(
      context: context,
      title: '确认离开会议',
      content: '您当前正在会议"$currentMeetingTitle"中。\n\n$action 将离开当前会议，是否继续？',
      confirmText: '确认离开',
      cancelText: '取消',
      isDangerous: true,
    );
  }

  /// 显示结束会议并创建新会议确认对话框（用于主持人创建新会议时）
  static Future<bool> showEndMeetingAndCreateNew({
    required BuildContext context,
    required String currentMeetingTitle,
  }) {
    return show(
      context: context,
      title: '结束当前会议',
      content: '您当前是会议"$currentMeetingTitle"的主持人。\n\n创建新会议将自动结束当前会议，所有参与者将被移除。是否继续？',
      confirmText: '确认结束并创建',
      cancelText: '取消',
      isDangerous: true,
    );
  }
}


