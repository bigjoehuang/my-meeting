import '../lib/models/user.dart';
import '../lib/models/meeting.dart';

/// Mock 数据工厂
class MockFactories {
  /// 创建测试用户
  static User createTestUser({
    int? id,
    String? username,
    String? email,
    String? nickname,
    String? avatarUrl,
  }) {
    return User(
      id: id ?? 1,
      username: username ?? 'testuser',
      email: email ?? 'test@example.com',
      nickname: nickname ?? '测试用户',
      avatarUrl: avatarUrl,
    );
  }

  /// 创建测试会议
  static Meeting createTestMeeting({
    int? id,
    String? meetingId,
    String? title,
    String? description,
    int? hostUserId,
    int? maxParticipants,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? createdAt,
    bool? isActive,
    bool? isHost,
  }) {
    return Meeting(
      id: id ?? 1,
      meetingId: meetingId ?? 'test-meeting-uuid',
      title: title ?? '测试会议',
      description: description ?? '这是一个测试会议',
      hostUserId: hostUserId ?? 1,
      maxParticipants: maxParticipants ?? 100,
      startTime: startTime,
      endTime: endTime,
      createdAt: createdAt ?? DateTime.now(),
      isActive: isActive ?? true,
      isHost: isHost,
    );
  }

  /// 创建测试参与者
  static Participant createTestParticipant({
    int? userId,
    String? username,
    String? nickname,
    String? avatarUrl,
    String? role,
    DateTime? joinedAt,
    bool? isMuted,
    bool? isMutedByHost,
    bool? isOnline,
    int? signalStrength,
  }) {
    return Participant(
      userId: userId ?? 1,
      username: username ?? 'testuser',
      nickname: nickname ?? '测试用户',
      avatarUrl: avatarUrl,
      role: role ?? 'participant',
      joinedAt: joinedAt ?? DateTime.now(),
      isMuted: isMuted ?? false,
      isMutedByHost: isMutedByHost ?? false,
      isOnline: isOnline ?? true,
      signalStrength: signalStrength,
    );
  }

  /// 创建测试邀请码
  static Invitation createTestInvitation({
    String? inviteCode,
    DateTime? expiresAt,
    int? maxUses,
    int? currentUses,
  }) {
    return Invitation(
      inviteCode: inviteCode ?? 'TEST123',
      expiresAt: expiresAt ?? DateTime.now().add(const Duration(hours: 1)),
      maxUses: maxUses ?? 10,
      currentUses: currentUses ?? 0,
    );
  }

  /// 创建测试登录响应
  static LoginResponse createTestLoginResponse({
    int? userId,
    String? username,
    String? email,
    String? nickname,
    String? avatarUrl,
    String? token,
    String? expiresAt,
  }) {
    return LoginResponse(
      userId: userId ?? 1,
      username: username ?? 'testuser',
      email: email ?? 'test@example.com',
      nickname: nickname ?? '测试用户',
      avatarUrl: avatarUrl,
      token: token ?? 'test-token',
      expiresAt: expiresAt ?? DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    );
  }

  /// 创建测试参与者列表
  static List<Participant> createTestParticipants({
    int count = 3,
    int? hostUserId,
  }) {
    final participants = <Participant>[];
    final hostId = hostUserId ?? 1;
    
    for (int i = 0; i < count; i++) {
      final userId = i + 1;
      participants.add(
        createTestParticipant(
          userId: userId,
          username: 'user$userId',
          nickname: '用户$userId',
          role: userId == hostId ? 'host' : 'participant',
        ),
      );
    }
    
    return participants;
  }
}


