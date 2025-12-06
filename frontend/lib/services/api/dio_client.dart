import 'dart:convert';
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
    
    // 配置 JSON 编码器，确保整数正确序列化
    _dio.transformer = BackgroundTransformer()..jsonDecodeCallback = (data) {
      return jsonDecode(data);
    };

    // 添加请求拦截器，自动添加 token 和记录请求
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
        
        // 确保请求体中的整数类型正确（修复可能的类型问题）
        // Dio 会自动序列化 Map 为 JSON，但需要确保类型正确
        if (options.data != null && options.data is Map) {
          final data = options.data as Map<String, dynamic>;
          final fixedData = <String, dynamic>{};
          
          for (final entry in data.entries) {
            final key = entry.key;
            final value = entry.value;
            
            // 确保整数类型正确（避免 double 类型）
            // 如果值是数字且是整数，转换为 int
            if (value is num) {
              if (value == value.roundToDouble()) {
                fixedData[key] = value.toInt();
              } else {
                fixedData[key] = value;
              }
            } else {
              fixedData[key] = value;
            }
          }
          
          // 更新请求体，让 Dio 自动序列化
          options.data = fixedData;
        }
        
        // 记录请求详情（用于调试）
        if (options.data != null) {
          try {
            final requestBody = options.data is String 
                ? options.data 
                : jsonEncode(options.data);
            debugPrint('📤 [Dio] 请求: ${options.method} ${options.path}');
            debugPrint('📤 [Dio] 请求体: $requestBody');
          } catch (e) {
            debugPrint('📤 [Dio] 请求体序列化失败: $e');
          }
        }
        
        handler.next(options);
      },
      onError: (error, handler) {
        // 记录错误详情
        if (error.response != null) {
          debugPrint('❌ [Dio] 错误响应: ${error.response?.statusCode}');
          debugPrint('❌ [Dio] 错误路径: ${error.requestOptions.path}');
          debugPrint('❌ [Dio] 错误响应数据: ${error.response?.data}');
          
          // 如果是 400 错误，记录请求体
          if (error.response?.statusCode == 400) {
            try {
              final requestBody = error.requestOptions.data is String 
                  ? error.requestOptions.data 
                  : jsonEncode(error.requestOptions.data);
              debugPrint('❌ [Dio] 400 错误请求体: $requestBody');
            } catch (e) {
              debugPrint('❌ [Dio] 请求体序列化失败: $e');
            }
          }
        }
        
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

