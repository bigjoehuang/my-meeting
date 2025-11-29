import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';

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
      );

      await _authService.saveLoginInfo(response.token, user);
      _currentUser = user;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      // 在控制台输出错误信息
      debugPrint('登录失败: $e');
      if (e is DioException) {
        debugPrint('DioException 详情:');
        debugPrint('  - 状态码: ${e.response?.statusCode}');
        debugPrint('  - 响应数据: ${e.response?.data}');
        debugPrint('  - 请求路径: ${e.requestOptions.path}');
        debugPrint('  - 错误类型: ${e.type}');
        debugPrint('  - 错误消息: ${e.message}');
      }
      notifyListeners();
      return false;
    }
  }

  /// 注册
  Future<bool> register(String username, String email, String password, String nickname) async {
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
      );

      await _authService.saveLoginInfo(loginResponse.token, loggedInUser);
      _currentUser = loggedInUser;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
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

