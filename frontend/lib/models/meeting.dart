/// 会议模型
class Meeting {
  final int id;
  final String meetingId; // UUID
  final String title;
  final String description;
  final int hostUserId;
  final int maxParticipants;
  final DateTime? startTime;
  final DateTime? endTime;
  final DateTime createdAt;
  final bool isActive; // 会议是否活跃

  Meeting({
    required this.id,
    required this.meetingId,
    required this.title,
    required this.description,
    required this.hostUserId,
    required this.maxParticipants,
    this.startTime,
    this.endTime,
    required this.createdAt,
    this.isActive = true, // 默认为活跃
  });

  factory Meeting.fromJson(Map<String, dynamic> json) {
    return Meeting(
      id: json['id'] as int,
      meetingId: json['meeting_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      hostUserId: json['host_user_id'] as int,
      maxParticipants: (json['max_participants'] as int?) ?? 100,
      startTime: json['start_time'] != null && json['start_time'] is String
          ? DateTime.parse(json['start_time'] as String)
          : null,
      endTime: json['end_time'] != null && json['end_time'] is String
          ? DateTime.parse(json['end_time'] as String)
          : null,
      createdAt: json['created_at'] != null && json['created_at'] is String
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(), // 如果没有创建时间，使用当前时间
      isActive: json['is_active'] as bool? ?? true, // 默认为活跃
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'meeting_id': meetingId,
      'title': title,
      'description': description,
      'host_user_id': hostUserId,
      'max_participants': maxParticipants,
      'start_time': startTime?.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'is_active': isActive,
    };
  }
}

/// 创建会议请求
class CreateMeetingRequest {
  final String title;
  final String description;
  final int maxParticipants;
  final DateTime? startTime;

  CreateMeetingRequest({
    required this.title,
    this.description = '',
    this.maxParticipants = 100,
    this.startTime,
  });

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'description': description,
      'max_participants': maxParticipants,
      if (startTime != null) 'start_time': '${startTime!.toIso8601String()}Z',
    };
  }
}

/// 邀请码
class Invitation {
  final String inviteCode;
  final DateTime expiresAt;
  final int maxUses;
  final int currentUses;

  Invitation({
    required this.inviteCode,
    required this.expiresAt,
    required this.maxUses,
    required this.currentUses,
  });

  factory Invitation.fromJson(Map<String, dynamic> json) {
    return Invitation(
      inviteCode: json['invite_code'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      maxUses: json['max_uses'] as int,
      currentUses: json['current_uses'] as int? ?? 0, // 如果没有返回，默认为0
    );
  }
}

/// 参与者
class Participant {
  final int userId;
  final String username;
  final String nickname;
  final String? avatarUrl; // 头像URL
  final String role; // 角色：host（主持人）或 participant（参与者）
  final DateTime joinedAt;
  final bool isMuted; // 麦克风状态
  final bool isMutedByHost; // 是否被主持人禁言
  final bool isOnline; // 在线状态
  final int? signalStrength; // 网络信号强度 (0-4, 0=无信号, 4=优秀)

  Participant({
    required this.userId,
    required this.username,
    required this.nickname,
    this.avatarUrl,
    required this.role,
    required this.joinedAt,
    this.isMuted = false, // 默认未静音
    this.isMutedByHost = false, // 默认未被主持人禁言
    this.isOnline = true, // 默认在线
    this.signalStrength, // 默认无信号强度信息
  });

  factory Participant.fromJson(Map<String, dynamic> json) {
    return Participant(
      userId: json['user_id'] as int,
      username: json['username'] as String,
      nickname: json['nickname'] as String,
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String? ?? 'participant', // 默认为参与者
      // 后端返回的是 join_time，不是 joined_at
      joinedAt: DateTime.parse(json['join_time'] as String),
      isMuted: json['is_muted'] as bool? ?? false, // 麦克风状态
      isMutedByHost: json['is_muted_by_host'] as bool? ?? false, // 是否被主持人禁言
      isOnline: json['is_online'] as bool? ?? true, // 在线状态
      signalStrength: json['signal_strength'] as int?, // 信号强度
    );
  }
  
  /// 是否是主持人
  bool get isHost => role == 'host';
  
  /// 复制并更新状态
  Participant copyWith({
    bool? isMuted,
    bool? isMutedByHost,
    bool? isOnline,
    int? signalStrength,
    String? role,
  }) {
    return Participant(
      userId: userId,
      username: username,
      nickname: nickname,
      avatarUrl: avatarUrl,
      role: role ?? this.role,
      joinedAt: joinedAt,
      isMuted: isMuted ?? this.isMuted,
      isMutedByHost: isMutedByHost ?? this.isMutedByHost,
      isOnline: isOnline ?? this.isOnline,
      signalStrength: signalStrength ?? this.signalStrength,
    );
  }
}

