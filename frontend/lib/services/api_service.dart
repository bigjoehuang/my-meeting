import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';
import '../models/user.dart';
import '../models/meeting.dart';
import '../models/message.dart';
import 'auth_service.dart';

/// API 服务类
/// 负责与后端 RESTful API 通信
class ApiService {
  late Dio _dio;
  final AuthService _authService;

  ApiService(this._authService) {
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
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) {
        if (error.response?.statusCode == 401) {
          // Token 过期，清除认证信息
          _authService.logout();
        }
        handler.next(error);
      },
    ));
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
      throw Exception('注册失败: ${e.toString()}');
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
      if (e is DioException) {
        debugPrint('DioException 详情:');
        debugPrint('  - 状态码: ${e.response?.statusCode}');
        debugPrint('  - 响应数据: ${e.response?.data}');
        debugPrint('  - 请求路径: ${e.requestOptions.path}');
        debugPrint('  - 请求数据: ${e.requestOptions.data}');
        debugPrint('  - 错误类型: ${e.type}');
        debugPrint('  - 错误消息: ${e.message}');
        if (e.response?.data != null) {
          debugPrint('  - 完整响应: ${e.response?.data}');
        }
      }
      throw Exception('登录失败: ${e.toString()}');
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
      throw Exception('获取用户信息失败: ${e.toString()}');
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
      throw Exception('创建会议失败: ${e.toString()}');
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
      throw Exception('获取会议信息失败: ${e.toString()}');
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
      throw Exception('创建邀请码失败: ${e.toString()}');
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
        );
      }
      throw Exception(response.data['message'] ?? '加入会议失败');
    } catch (e) {
      throw Exception('加入会议失败: ${e.toString()}');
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
      throw Exception('离开会议失败: ${e.toString()}');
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
      throw Exception('获取参与者列表失败: ${e.toString()}');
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
      throw Exception('发送消息失败: ${e.toString()}');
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
      throw Exception('获取消息列表失败: ${e.toString()}');
    }
  }
}

