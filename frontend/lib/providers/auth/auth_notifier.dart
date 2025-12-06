import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../models/user.dart';
import '../../utils/error_handler.dart';
import '../services_providers.dart';
import 'auth_state.dart';

part 'auth_notifier.g.dart';

/// 认证状态管理 Notifier
@riverpod
class AuthNotifier extends _$AuthNotifier {
  @override
  AuthState build() {
    // 初始化时检查登录状态
    // 注意：这里需要等待 authService 初始化完成
    // 但由于 build 是同步的，我们使用 FutureProvider 或延迟初始化
    final authService = ref.watch(authServiceProvider);
    final currentUser = authService.currentUser;
    final isLoggedIn = authService.isLoggedIn;
    
    return AuthState(
      currentUser: currentUser,
      isLoggedIn: isLoggedIn,
    );
  }
  
  /// 初始化（在应用启动时调用）
  Future<void> initialize() async {
    final authService = ref.read(authServiceProvider);
    await authService.init();
    // 更新状态
    final currentUser = authService.currentUser;
    final isLoggedIn = authService.isLoggedIn;
    state = state.copyWith(
      currentUser: currentUser,
      isLoggedIn: isLoggedIn,
    );
  }

  /// 登录
  Future<bool> login(String username, String password) async {
    debugPrint('🔐 [用户操作] 开始登录 - 用户名: $username');
    state = state.copyWith(isLoading: true, error: null);

    try {
      final apiService = ref.read(apiServiceProvider);
      final authService = ref.read(authServiceProvider);
      
      final response = await apiService.login(
        LoginRequest(username: username, password: password),
      );

      final user = User(
        id: response.userId,
        username: response.username,
        email: response.email,
        nickname: response.nickname,
        avatarUrl: response.avatarUrl,
      );

      await authService.saveLoginInfo(response.token, user);
      
      state = state.copyWith(
        currentUser: user,
        isLoading: false,
        isLoggedIn: true,
      );
      
      debugPrint('✅ [用户操作] 登录成功 - 用户ID: ${user.id}, 用户名: ${user.username}, 昵称: ${user.nickname}');
      return true;
    } catch (e) {
      // 使用错误处理工具获取友好的错误消息
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '登录失败，请检查用户名和密码');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      debugPrint('❌ [用户操作] 登录失败 - 用户名: $username, 错误: $e');
      return false;
    }
  }

  /// 注册
  Future<bool> register(String username, String email, String password, String nickname, {String? avatarUrl}) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final apiService = ref.read(apiServiceProvider);
      final authService = ref.read(authServiceProvider);
      
      await apiService.register(
        RegisterRequest(
          username: username,
          email: email,
          password: password,
          nickname: nickname,
          avatarUrl: avatarUrl,
        ),
      );

      // 注册成功后自动登录
      final loginResponse = await apiService.login(
        LoginRequest(username: username, password: password),
      );

      final loggedInUser = User(
        id: loginResponse.userId,
        username: loginResponse.username,
        email: loginResponse.email,
        nickname: loginResponse.nickname,
        avatarUrl: loginResponse.avatarUrl,
      );

      await authService.saveLoginInfo(loginResponse.token, loggedInUser);
      
      state = state.copyWith(
        currentUser: loggedInUser,
        isLoading: false,
        isLoggedIn: true,
      );
      
      return true;
    } catch (e) {
      final errorMessage = ErrorHandler.getFriendlyMessage(e, '注册失败，请稍后重试');
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      return false;
    }
  }

  /// 登出
  Future<void> logout() async {
    final authService = ref.read(authServiceProvider);
    await authService.logout();
    state = state.copyWith(
      currentUser: null,
      isLoggedIn: false,
    );
  }
}

