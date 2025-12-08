/// WebSocket 信令消息类型
enum SignalingMessageType {
  offer,
  answer,
  candidate,
  mute,
  video,
  screenShare,
  chat,
  join,
  leave,
  connected,
  meetingEnded, // 会议已结束
  kick, // 被主持人移除
  ping, // 心跳ping
  pong, // 心跳pong
  ack, // 消息确认
  signalStrength, // 信号强度
  hostTransferred, // 主持人转交
  unknown,
}

/// WebSocket 信令消息
class SignalingMessage {
  final SignalingMessageType type;
  final String from;
  final String? to;
  final String? meetingId;
  final Map<String, dynamic> data;

  SignalingMessage({
    required this.type,
    required this.from,
    this.to,
    this.meetingId,
    required this.data,
  });

  factory SignalingMessage.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    SignalingMessageType type;
    switch (typeStr) {
      case 'offer':
        type = SignalingMessageType.offer;
        break;
      case 'answer':
        type = SignalingMessageType.answer;
        break;
      case 'candidate':
        type = SignalingMessageType.candidate;
        break;
      case 'mute':
        type = SignalingMessageType.mute;
        break;
      case 'video':
        type = SignalingMessageType.video;
        break;
      case 'screen_share':
        type = SignalingMessageType.screenShare;
        break;
      case 'chat':
        type = SignalingMessageType.chat;
        break;
      case 'join':
        type = SignalingMessageType.join;
        break;
      case 'leave':
        type = SignalingMessageType.leave;
        break;
      case 'connected':
        type = SignalingMessageType.connected;
        break;
      case 'meeting_ended':
        type = SignalingMessageType.meetingEnded;
        break;
      case 'kick':
        type = SignalingMessageType.kick;
        break;
      case 'ping':
        type = SignalingMessageType.ping;
        break;
      case 'pong':
        type = SignalingMessageType.pong;
        break;
      case 'ack':
        type = SignalingMessageType.ack;
        break;
      case 'signal_strength':
        type = SignalingMessageType.signalStrength;
        break;
      case 'host_transferred':
        type = SignalingMessageType.hostTransferred;
        break;
      default:
        type = SignalingMessageType.unknown;
    }

    return SignalingMessage(
      type: type,
      from: json['from'] as String,
      to: json['to'] as String?,
      meetingId: json['meeting_id'] as String?,
      data: json['data'] as Map<String, dynamic>,
    );
  }

  Map<String, dynamic> toJson() {
    String typeStr;
    switch (type) {
      case SignalingMessageType.offer:
        typeStr = 'offer';
        break;
      case SignalingMessageType.answer:
        typeStr = 'answer';
        break;
      case SignalingMessageType.candidate:
        typeStr = 'candidate';
        break;
      case SignalingMessageType.mute:
        typeStr = 'mute';
        break;
      case SignalingMessageType.video:
        typeStr = 'video';
        break;
      case SignalingMessageType.screenShare:
        typeStr = 'screen_share';
        break;
      case SignalingMessageType.chat:
        typeStr = 'chat';
        break;
      case SignalingMessageType.join:
        typeStr = 'join';
        break;
      case SignalingMessageType.leave:
        typeStr = 'leave';
        break;
      case SignalingMessageType.connected:
        typeStr = 'connected';
        break;
      case SignalingMessageType.meetingEnded:
        typeStr = 'meeting_ended';
        break;
      case SignalingMessageType.kick:
        typeStr = 'kick';
        break;
      case SignalingMessageType.ping:
        typeStr = 'ping';
        break;
      case SignalingMessageType.pong:
        typeStr = 'pong';
        break;
      case SignalingMessageType.ack:
        typeStr = 'ack';
        break;
      default:
        typeStr = 'unknown';
    }
    return {
      'type': typeStr,
      'from': from,
      if (to != null) 'to': to,
      if (meetingId != null) 'meeting_id': meetingId,
      'data': data,
    };
  }
}










