/// 聊天消息模型
class ChatMessage {
  final int id;
  final int meetingId;
  final int senderUserId;
  final String messageType;
  final String content;
  final DateTime sentAt;

  ChatMessage({
    required this.id,
    required this.meetingId,
    required this.senderUserId,
    required this.messageType,
    required this.content,
    required this.sentAt,
  });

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

