/// 用户模型
class User {
  final int id;
  final String username;
  final String email;
  final String nickname;

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.nickname,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String,
      nickname: json['nickname'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'nickname': nickname,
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

  RegisterRequest({
    required this.username,
    required this.email,
    required this.password,
    required this.nickname,
  });

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'email': email,
      'password': password,
      'nickname': nickname,
    };
  }
}

/// 登录响应
class LoginResponse {
  final int userId;
  final String username;
  final String email;
  final String nickname;
  final String token;
  final String expiresAt;

  LoginResponse({
    required this.userId,
    required this.username,
    required this.email,
    required this.nickname,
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
      token: data['token'] as String,
      expiresAt: data['expires_at'] as String,
    );
  }
}

