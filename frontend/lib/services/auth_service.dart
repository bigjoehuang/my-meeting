import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';

/// 认证服务
/// 管理用户登录状态和 token
class AuthService {
  static const String _tokenKey = 'auth_token';
  static const String _userIdKey = 'user_id';
  static const String _usernameKey = 'username';
  static const String _emailKey = 'email';
  static const String _nicknameKey = 'nickname';

  String? _token;
  User? _currentUser;

  /// 获取当前 token
  String? get token => _token;

  /// 获取当前用户
  User? get currentUser => _currentUser;

  /// 是否已登录
  bool get isLoggedIn => _token != null && _currentUser != null;

  /// 初始化：从本地存储加载 token
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    final userId = prefs.getInt(_userIdKey);
    final username = prefs.getString(_usernameKey);
    final email = prefs.getString(_emailKey);
    final nickname = prefs.getString(_nicknameKey);

    if (token != null && userId != null && username != null) {
      _token = token;
      _currentUser = User(
        id: userId,
        username: username,
        email: email ?? '',
        nickname: nickname ?? username,
      );
    }
  }

  /// 保存登录信息
  Future<void> saveLoginInfo(String token, User user) async {
    _token = token;
    _currentUser = user;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setInt(_userIdKey, user.id);
    await prefs.setString(_usernameKey, user.username);
    await prefs.setString(_emailKey, user.email);
    await prefs.setString(_nicknameKey, user.nickname);
  }

  /// 登出
  Future<void> logout() async {
    _token = null;
    _currentUser = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userIdKey);
    await prefs.remove(_usernameKey);
    await prefs.remove(_emailKey);
    await prefs.remove(_nicknameKey);
  }
}

