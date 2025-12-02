/// 用户模型
class User {
  final int id;
  final String username;
  final String email;
  final String nickname;
  final String? avatarUrl; // 头像URL

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.nickname,
    this.avatarUrl,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String,
      nickname: json['nickname'] as String,
      avatarUrl: json['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'nickname': nickname,
      'avatar_url': avatarUrl,
    };
  }
}

/// 登录请求
class LoginRequest {
  final String username;
  final String password;

  LoginRequest({
    required this.username,
    required this.password,
  });

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'password': password,
    };
  }
}

/// 注册请求
class RegisterRequest {
  final String username;
  final String email;
  final String password;
  final String nickname;
  final String? avatarUrl; // 头像URL（系统头像或上传的头像URL）

  RegisterRequest({
    required this.username,
    required this.email,
    required this.password,
    required this.nickname,
    this.avatarUrl,
  });

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'email': email,
      'password': password,
      'nickname': nickname,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
    };
  }
}

/// 登录响应
class LoginResponse {
  final int userId;
  final String username;
  final String email;
  final String nickname;
  final String? avatarUrl;
  final String token;
  final String expiresAt;

  LoginResponse({
    required this.userId,
    required this.username,
    required this.email,
    required this.nickname,
    this.avatarUrl,
    required this.token,
    required this.expiresAt,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    return LoginResponse(
      userId: data['user_id'] as int,
      username: data['username'] as String,
      email: data['email'] as String,
      nickname: data['nickname'] as String,
      avatarUrl: data['avatar_url'] as String?,
      token: data['token'] as String,
      expiresAt: data['expires_at'] as String,
    );
  }
}

/// 系统头像列表
class SystemAvatars {
  static const List<String> avatars = [
    '👤', '👨', '👩', '👨‍💼', '👩‍💼', '👨‍🔬', '👩‍🔬',
    '👨‍⚕️', '👩‍⚕️', '👨‍🎓', '👩‍🎓', '👨‍🏫', '👩‍🏫',
    '👨‍🎨', '👩‍🎨', '👨‍🚀', '👩‍🚀', '👨‍✈️', '👩‍✈️',
    '🧑', '🧑‍💼', '🧑‍🔬', '🧑‍⚕️', '🧑‍🎓', '🧑‍🏫',
    '🤵', '👰', '🎅', '🤶', '🧙', '🧙‍♀️',
  ];
  
  /// 获取默认头像（根据用户ID生成）
  static String getDefaultAvatar(int userId) {
    return avatars[userId % avatars.length];
  }
  
  /// 获取随机头像
  static String getRandomAvatar() {
    return avatars[DateTime.now().millisecondsSinceEpoch % avatars.length];
  }
}

