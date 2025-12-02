/// 消息发送状态
enum MessageSendStatus {
  sending,    // 发送中
  sent,        // 已发送
  failed,      // 发送失败
}

/// 聊天消息模型
class ChatMessage {
  final int id;
  final int meetingId;
  final int senderUserId;
  final String messageType;
  final String content;
  final DateTime sentAt;
  MessageSendStatus? sendStatus; // 发送状态（仅用于本地消息）

  ChatMessage({
    required this.id,
    required this.meetingId,
    required this.senderUserId,
    required this.messageType,
    required this.content,
    required this.sentAt,
    this.sendStatus,
  });
  
  /// 复制并更新发送状态
  ChatMessage copyWith({MessageSendStatus? sendStatus}) {
    return ChatMessage(
      id: id,
      meetingId: meetingId,
      senderUserId: senderUserId,
      messageType: messageType,
      content: content,
      sentAt: sentAt,
      sendStatus: sendStatus ?? this.sendStatus,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as int,
      meetingId: json['meeting_id'] as int,
      senderUserId: json['sender_user_id'] as int,
      messageType: json['message_type'] as String,
      content: json['content'] as String,
      sentAt: DateTime.parse(json['sent_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'meeting_id': meetingId,
      'sender_user_id': senderUserId,
      'message_type': messageType,
      'content': content,
      'sent_at': sentAt.toIso8601String(),
    };
  }
}

/// 发送消息请求
class SendMessageRequest {
  final String messageType;
  final String content;

  SendMessageRequest({
    required this.messageType,
    required this.content,
  });

  Map<String, dynamic> toJson() {
    return {
      'message_type': messageType,
      'content': content,
    };
  }
}

