import 'package:flutter/foundation.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';
import '../utils/error_handler.dart';

/// 认证状态管理
class AuthProvider with ChangeNotifier {
  final AuthService _authService;
  final ApiService _apiService;

  AuthProvider(this._authService, this._apiService) {
    _init();
  }

  User? _currentUser;
  bool _isLoading = false;
  String? _error;

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _authService.isLoggedIn;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// 初始化
  Future<void> _init() async {
    await _authService.init();
    _currentUser = _authService.currentUser;
    notifyListeners();
  }

  /// 登录
  Future<bool> login(String username, String password) async {
    debugPrint('🔐 [用户操作] 开始登录 - 用户名: $username');
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _apiService.login(
        LoginRequest(username: username, password: password),
      );

      final user = User(
        id: response.userId,
        username: response.username,
        email: response.email,
        nickname: response.nickname,
        avatarUrl: response.avatarUrl,
      );

      await _authService.saveLoginInfo(response.token, user);
      _currentUser = user;
      _isLoading = false;
      debugPrint('✅ [用户操作] 登录成功 - 用户ID: ${user.id}, 用户名: ${user.username}, 昵称: ${user.nickname}');
      notifyListeners();
      return true;
    } catch (e) {
      // 使用错误处理工具获取友好的错误消息
      _error = ErrorHandler.getFriendlyMessage(e, '登录失败，请检查用户名和密码');
      _isLoading = false;
      debugPrint('❌ [用户操作] 登录失败 - 用户名: $username, 错误: $e');
      notifyListeners();
      return false;
    }
  }

  /// 注册
  Future<bool> register(String username, String email, String password, String nickname, {String? avatarUrl}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _apiService.register(
        RegisterRequest(
          username: username,
          email: email,
          password: password,
          nickname: nickname,
          avatarUrl: avatarUrl,
        ),
      );

      // 注册成功后自动登录
      final loginResponse = await _apiService.login(
        LoginRequest(username: username, password: password),
      );

      final loggedInUser = User(
        id: loginResponse.userId,
        username: loginResponse.username,
        email: loginResponse.email,
        nickname: loginResponse.nickname,
        avatarUrl: loginResponse.avatarUrl,
      );

      await _authService.saveLoginInfo(loginResponse.token, loggedInUser);
      _currentUser = loggedInUser;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ErrorHandler.getFriendlyMessage(e, '注册失败，请稍后重试');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// 登出
  Future<void> logout() async {
    await _authService.logout();
    _currentUser = null;
    notifyListeners();
  }
}

