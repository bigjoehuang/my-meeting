import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../config/api_config.dart';
import '../auth_service.dart';

/// Dio 客户端配置
class DioClient {
  final AuthService _authService;
  late Dio _dio;

  DioClient(this._authService) {
    _initDio();
  }

  /// 初始化 Dio 实例
  void _initDio() {
    _dio = Dio(BaseOptions(
      baseUrl: ApiConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'Content-Type': 'application/json',
      },
    ));

    // 添加请求拦截器，自动添加 token
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = _authService.token;
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        } else {
          debugPrint('⚠️ 警告: token 为空，无法添加 Authorization header');
          debugPrint('   当前登录状态: ${_authService.isLoggedIn}');
          debugPrint('   当前用户: ${_authService.currentUser?.username ?? "null"}');
        }
        handler.next(options);
      },
      onError: (error, handler) {
        if (error.response?.statusCode == 401) {
          debugPrint('❌ 401 错误: Token 过期或无效');
          debugPrint('   响应数据: ${error.response?.data}');
          // Token 过期，清除认证信息
          _authService.logout();
        }
        handler.next(error);
      },
    ));
  }

  /// 获取 Dio 实例
  Dio get dio => _dio;

  /// 重新初始化 Dio（当服务器地址改变时调用）
  void reinitialize() {
    _initDio();
  }
}

