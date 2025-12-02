import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';
import '../models/user.dart';
import '../models/meeting.dart';
import '../models/message.dart';
import 'auth_service.dart';
import '../utils/error_handler.dart';

/// API 服务类
/// 负责与后端 RESTful API 通信
class ApiService {
  late Dio _dio;
  final AuthService _authService;

  ApiService(this._authService) {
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
          // debugPrint('✅ 添加 Authorization header: Bearer ${token.substring(0, token.length > 20 ? 20 : token.length)}...');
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

  /// 重新初始化 Dio（当服务器地址改变时调用）
  void reinitialize() {
    _initDio();
  }

  /// 用户注册
  Future<User> register(RegisterRequest request) async {
    try {
      final response = await _dio.post(
        ApiConfig.registerEndpoint,
        data: request.toJson(),
      );
      if (response.data['code'] == 200) {
        return User.fromJson(response.data['data']);
      }
      throw Exception(response.data['message'] ?? '注册失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '注册失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 用户登录
  Future<LoginResponse> login(LoginRequest request) async {
    try {
      final response = await _dio.post(
        ApiConfig.loginEndpoint,
        data: request.toJson(),
      );
      if (response.data['code'] == 200) {
        return LoginResponse.fromJson(response.data);
      }
      final errorMessage = response.data['message'] ?? '登录失败';
      debugPrint('登录 API 返回错误: $errorMessage');
      debugPrint('响应数据: ${response.data}');
      throw Exception(errorMessage);
    } catch (e) {
      // 在控制台输出详细错误信息
      debugPrint('登录 API 调用失败: $e');
      
      // 提取友好的错误消息
      String friendlyMessage = '登录失败';
      
      if (e is DioException) {
        debugPrint('DioException 详情:');
        debugPrint('  - 状态码: ${e.response?.statusCode}');
        debugPrint('  - 响应数据: ${e.response?.data}');
        debugPrint('  - 请求路径: ${e.requestOptions.path}');
        debugPrint('  - 错误类型: ${e.type}');
        debugPrint('  - 错误消息: ${e.message}');
        
        // 尝试从响应中提取错误消息
        if (e.response?.data != null) {
          final errorData = e.response!.data;
          if (errorData is Map<String, dynamic>) {
            // 优先使用后端返回的 message
            final message = errorData['message'];
            if (message != null && message is String) {
              friendlyMessage = message;
            } else if (errorData['error'] != null) {
              // 如果没有 message，尝试使用 error 字段
              final error = errorData['error'].toString();
              if (error.contains('password') || error.contains('密码')) {
                friendlyMessage = '密码错误';
              } else if (error.contains('user') || error.contains('用户')) {
                friendlyMessage = '用户名不存在';
              } else {
                friendlyMessage = error;
              }
            }
          }
        }
        
        // 如果是 401 错误但没有具体消息，使用默认提示
        if (e.response?.statusCode == 401 && friendlyMessage == '登录失败') {
          friendlyMessage = '用户名或密码错误';
        }
      } else if (e is Exception) {
        // 如果已经是友好的错误消息，直接使用
        final message = e.toString().replaceFirst('Exception: ', '');
        if (message.contains('密码错误') || 
            message.contains('用户名不存在') || 
            message.contains('用户名或密码错误')) {
          friendlyMessage = message;
        }
      }
      
      throw Exception(friendlyMessage);
    }
  }

  /// 获取用户信息
  Future<User> getUserProfile(int userId) async {
    try {
      final response = await _dio.get('${ApiConfig.userProfileEndpoint}/$userId');
      if (response.data['code'] == 200) {
        return User.fromJson(response.data['data']);
      }
      throw Exception(response.data['message'] ?? '获取用户信息失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取用户信息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 创建会议
  Future<Meeting> createMeeting(CreateMeetingRequest request) async {
    try {
      final response = await _dio.post(
        ApiConfig.meetingsEndpoint,
        data: request.toJson(),
      );
      // 后端可能返回 200 或 201 状态码
      if (response.data['code'] == 200 || response.statusCode == 201 || response.statusCode == 200) {
        final data = response.data['data'];
        return Meeting(
          id: data['id'] as int,
          meetingId: data['meeting_id'] as String,
          title: data['title'] as String,
          description: data['description'] as String? ?? '',
          hostUserId: data['host_user_id'] as int,
          maxParticipants: data['max_participants'] as int? ?? 100,
          createdAt: DateTime.now(),
        );
      }
      throw Exception(response.data['message'] ?? '创建会议失败');
    } catch (e) {
      // 特殊处理：如果用户已在其他会议中
      if (e is DioException && e.response?.data != null) {
        final errorData = e.response!.data;
        if (errorData is Map<String, dynamic>) {
          final error = errorData['error']?.toString() ?? '';
          if (error.contains('user is already in another meeting') || 
              error.contains('已在其他会议中')) {
            throw Exception('您已在其他会议中，请先离开当前会议后再创建新会议');
          }
        }
      }
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '创建会议失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取会议信息
  Future<Meeting> getMeeting(int meetingId) async {
    try {
      final response = await _dio.get('${ApiConfig.meetingsEndpoint}/$meetingId');
      if (response.data['code'] == 200) {
        return Meeting.fromJson(response.data['data']);
      }
      throw Exception(response.data['message'] ?? '获取会议信息失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取会议信息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 创建邀请码
  Future<Invitation> createInvitation(int meetingId, {int expiresInMinutes = 60, int maxUses = 10}) async {
    try {
      // 后端期望 expiration_hours（小时），且最小值为1
      // 将分钟转换为小时，至少为1小时
      final expirationHours = (expiresInMinutes / 60).ceil();
      final hours = expirationHours < 1 ? 1 : expirationHours;
      
      final response = await _dio.post(
        ApiConfig.invitationsEndpoint.replaceAll('{id}', meetingId.toString()),
        data: {
          'expiration_hours': hours,  // 后端期望的字段名和单位
          'max_uses': maxUses,
        },
      );
      if (response.data['code'] == 200 || response.statusCode == 201) {
        return Invitation.fromJson(response.data['data']);
      }
      throw Exception(response.data['message'] ?? '创建邀请码失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '创建邀请码失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 加入会议（只需要邀请码）
  Future<Meeting> joinMeeting(String inviteCode) async {
    try {
      final response = await _dio.post(
        ApiConfig.joinEndpoint,
        data: {
          'invite_code': inviteCode,
        },
      );
      if (response.data['code'] == 200) {
        final data = response.data['data'];
        // 返回会议信息（从响应中获取）
        return Meeting(
          id: data['meeting_id'] as int,
          meetingId: data['meeting_uuid'] as String,
          title: data['meeting_title'] as String,
          description: '',
          hostUserId: 0, // 响应中没有提供
          maxParticipants: 100,
          createdAt: DateTime.now(),
          isActive: data['is_active'] as bool? ?? true,
        );
      }
      throw Exception(response.data['message'] ?? '加入会议失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '加入会议失败，请检查邀请码是否正确');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取用户当前所在的活跃会议
  Future<Meeting?> getUserActiveMeeting() async {
    try {
      final response = await _dio.get(ApiConfig.userActiveMeetingEndpoint);
      if (response.data['code'] == 200) {
        final data = response.data['data'];
        if (data == null || data is! Map<String, dynamic>) {
          return null; // 用户不在任何会议中
        }
        try {
          return Meeting.fromJson(data);
        } catch (e) {
          debugPrint('解析会议数据失败: $e, data: $data');
          return null;
        }
      }
      return null;
    } catch (e) {
      // 如果返回 200 但 data 为 null，表示用户不在任何会议中
      if (e is DioException) {
        if (e.response?.statusCode == 200) {
          return null;
        }
        // 如果是 404 或其他错误，也返回 null（用户不在任何会议中）
        if (e.response?.statusCode == 404 || e.response?.statusCode == 400) {
          return null;
        }
      }
      debugPrint('获取用户当前会议失败: $e');
      // 不抛出异常，返回 null 表示用户不在任何会议中
      return null;
    }
  }

  /// 结束会议（仅主持人）
  Future<void> endMeeting(int meetingId) async {
    try {
      final response = await _dio.post(ApiConfig.endMeetingEndpoint(meetingId));
      if (response.data['code'] == 200 || response.statusCode == 200) {
        return;
      }
      throw Exception(response.data['message'] ?? '结束会议失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '结束会议失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 离开会议
  Future<void> leaveMeeting(int meetingId) async {
    try {
      final response = await _dio.post(
        ApiConfig.leaveEndpoint,
        data: {
          'meeting_id': meetingId,
        },
      );
      if (response.data['code'] != 200) {
        throw Exception(response.data['message'] ?? '离开会议失败');
      }
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '离开会议失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 控制参与者的麦克风（仅主持人）
  Future<void> controlParticipantMute(int meetingId, int userId, bool isMuted) async {
    try {
      final response = await _dio.post(
        ApiConfig.controlParticipantMuteEndpoint(meetingId),
        data: {
          'user_id': userId,
          'is_muted': isMuted,
        },
      );
      if (response.data['code'] != 200) {
        throw Exception(response.data['message'] ?? '控制麦克风失败');
      }
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '控制麦克风失败');
      throw Exception(friendlyMessage);
    }
  }

  /// 移除参会者（仅主持人）
  Future<void> removeParticipant(int meetingId, int userId) async {
    try {
      final response = await _dio.post(
        ApiConfig.removeParticipantEndpoint(meetingId),
        data: {
          'user_id': userId,
        },
      );
      if (response.data['code'] != 200) {
        throw Exception(response.data['message'] ?? '移除参会者失败');
      }
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '移除参会者失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 转交主持人身份（仅当前主持人）
  Future<void> transferHost(int meetingId, int newHostUserId) async {
    try {
      final response = await _dio.post(
        ApiConfig.transferHostEndpoint(meetingId),
        data: {
          'new_host_user_id': newHostUserId,
        },
      );
      if (response.data['code'] != 200) {
        throw Exception(response.data['message'] ?? '转交主持人身份失败');
      }
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '转交主持人身份失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取参与者列表
  Future<List<Participant>> getParticipants(int meetingId) async {
    try {
      final response = await _dio.get(
        ApiConfig.participantsEndpoint.replaceAll('{id}', meetingId.toString()),
      );
      if (response.data['code'] == 200) {
        final data = response.data['data'];
        if (data['participants'] is List) {
          return (data['participants'] as List)
              .map((json) => Participant.fromJson(json))
              .toList();
        }
        return [];
      }
      throw Exception(response.data['message'] ?? '获取参与者列表失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取参与者列表失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 发送消息
  Future<ChatMessage> sendMessage(int meetingId, SendMessageRequest request) async {
    try {
      final response = await _dio.post(
        ApiConfig.messagesEndpoint.replaceAll('{id}', meetingId.toString()),
        data: request.toJson(),
      );
      if (response.data['code'] == 200) {
        return ChatMessage.fromJson(response.data['data']);
      }
      throw Exception(response.data['message'] ?? '发送消息失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '发送消息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取消息列表
  Future<List<ChatMessage>> getMessages(int meetingId, {int limit = 50, int? beforeId}) async {
    try {
      final queryParams = {'limit': limit};
      if (beforeId != null) {
        queryParams['before_id'] = beforeId;
      }
      final response = await _dio.get(
        ApiConfig.messagesEndpoint.replaceAll('{id}', meetingId.toString()),
        queryParameters: queryParams,
      );
      if (response.data['code'] == 200) {
        final data = response.data['data'];
        if (data['messages'] is List) {
          return (data['messages'] as List)
              .map((json) => ChatMessage.fromJson(json))
              .toList();
        }
        return [];
      }
      throw Exception(response.data['message'] ?? '获取消息列表失败');
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取消息列表失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }
}

