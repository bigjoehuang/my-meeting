import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/user.dart';
import '../models/meeting.dart';
import '../models/message.dart';
import 'auth_service.dart';
import '../utils/error_handler.dart';
import 'api/dio_client.dart';
import 'api/api_client.dart';

/// API 服务类
/// 负责与后端 RESTful API 通信
/// 使用 Retrofit 风格的网络层
class ApiService {
  final DioClient _dioClient;
  late ApiClient _apiClient;

  ApiService(AuthService authService) : _dioClient = DioClient(authService) {
    _apiClient = ApiClient(_dioClient.dio);
  }

  /// 重新初始化 Dio（当服务器地址改变时调用）
  void reinitialize() {
    _dioClient.reinitialize();
    _apiClient = ApiClient(_dioClient.dio);
  }

  /// 用户注册
  Future<User> register(RegisterRequest request) async {
    try {
      final response = await _apiClient.register(request);
      return response.getDataOrThrow();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '注册失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 用户登录
  Future<LoginResponse> login(LoginRequest request) async {
    try {
      final response = await _apiClient.login(request);
      final data = response.getDataOrThrow();
      return data.toLoginResponse();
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
      final response = await _apiClient.getUserProfile(userId);
      return response.getDataOrThrow();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取用户信息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 创建会议
  Future<Meeting> createMeeting(CreateMeetingRequest request) async {
    try {
      final response = await _apiClient.createMeeting(request);
      return response.getDataOrThrow();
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
      final response = await _apiClient.getMeeting(meetingId);
      return response.getDataOrThrow();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取会议信息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 创建邀请码
  Future<Invitation> createInvitation(int meetingId, {int expiresInMinutes = 60, int maxUses = 10}) async {
    debugPrint('createInvitation [用户操作] 开始创建邀请码 - 会议ID: $meetingId, 过期时间: $expiresInMinutes 分钟, 最大使用次数: $maxUses');

    try {
      // 确保参数类型正确
      if (meetingId <= 0) {
        throw Exception('会议ID无效');
      }
      if (expiresInMinutes <= 0) {
        throw Exception('过期时间无效');
      }
      if (maxUses < 0) {
        throw Exception('最大使用次数无效');
      }
      
      // 后端期望 expiration_hours（小时），且最小值为1
      // 将分钟转换为小时，至少为1小时
      final expirationHours = (expiresInMinutes / 60).ceil();
      final hours = expirationHours < 1 ? 1 : expirationHours;
      
      final response = await _apiClient.createInvitation(
        meetingId,
        {
          'expiration_hours': hours,
          'max_uses': maxUses,
        },
      );
      return response.getDataOrThrow();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '创建邀请码失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 加入会议（只需要邀请码）
  Future<Meeting> joinMeeting(String inviteCode) async {
    try {
      final response = await _apiClient.joinMeeting({
        'invite_code': inviteCode,
      });
      final data = response.getDataOrThrow();
      return data.toMeeting();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '加入会议失败，请检查邀请码是否正确');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取用户当前所在的活跃会议
  Future<Meeting?> getUserActiveMeeting() async {
    try {
      final response = await _apiClient.getUserActiveMeeting();
      final data = response.data;
      if (data == null) {
        return null; // 用户不在任何会议中
      }
      return data;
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
      await _apiClient.endMeeting(meetingId);
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '结束会议失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 离开会议
  Future<void> leaveMeeting(int meetingId) async {
    try {
      // 确保参数类型正确
      if (meetingId <= 0) {
        throw Exception('会议ID无效');
      }
      
      await _apiClient.leaveMeeting({
        'meeting_id': meetingId,
      });
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '离开会议失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 控制参与者的麦克风（仅主持人）
  Future<void> controlParticipantMute(int meetingId, int userId, bool isMuted) async {
    try {
      // 确保参数类型正确
      if (userId <= 0) {
        throw Exception('用户ID无效');
      }
      if (meetingId <= 0) {
        throw Exception('会议ID无效');
      }
      
      final body = <String, dynamic>{
        'user_id': userId,
        'is_muted': isMuted,
      };
      
      debugPrint('📤 [API] 控制参与者麦克风 - 会议ID: $meetingId, 用户ID: $userId, 静音: $isMuted');
      debugPrint('📤 [API] 请求体: $body');
      
      await _apiClient.controlParticipantMute(
        meetingId,
        body,
      );
      
      debugPrint('✅ [API] 控制参与者麦克风成功');
    } catch (e) {
      debugPrint('❌ [API] 控制参与者麦克风失败: $e');
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '控制麦克风失败');
      throw Exception(friendlyMessage);
    }
  }

  /// 移除参会者（仅主持人）
  Future<void> removeParticipant(int meetingId, int userId) async {
    try {
      // 确保参数类型正确
      if (userId <= 0) {
        throw Exception('用户ID无效');
      }
      if (meetingId <= 0) {
        throw Exception('会议ID无效');
      }
      
      await _apiClient.removeParticipant(
        meetingId,
        {
          'user_id': userId,
        },
      );
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '移除参会者失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 转交主持人身份（仅当前主持人）
  Future<void> transferHost(int meetingId, int newHostUserId) async {
    try {
      // 确保参数类型正确
      if (newHostUserId <= 0) {
        throw Exception('新主持人用户ID无效');
      }
      if (meetingId <= 0) {
        throw Exception('会议ID无效');
      }
      
      await _apiClient.transferHost(
        meetingId,
        {
          'new_host_user_id': newHostUserId,
        },
      );
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '转交主持人身份失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取参与者列表
  Future<List<Participant>> getParticipants(int meetingId) async {
    try {
      final response = await _apiClient.getParticipants(meetingId);
      final data = response.getDataOrThrow();
      return data.participants
          .map((json) => Participant.fromJson(json))
          .toList();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取参与者列表失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 发送消息
  Future<ChatMessage> sendMessage(int meetingId, SendMessageRequest request) async {
    try {
      final response = await _apiClient.sendMessage(meetingId, request);
      return response.getDataOrThrow();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '发送消息失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }

  /// 获取消息列表
  Future<List<ChatMessage>> getMessages(int meetingId, {int limit = 50, int? beforeId}) async {
    try {
      final response = await _apiClient.getMessages(meetingId, limit, beforeId);
      final data = response.getDataOrThrow();
      return data.messages
          .map((json) => ChatMessage.fromJson(json))
          .toList();
    } catch (e) {
      final friendlyMessage = ErrorHandler.getFriendlyMessage(e, '获取消息列表失败，请稍后重试');
      throw Exception(friendlyMessage);
    }
  }
}
