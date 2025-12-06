import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';
import 'package:json_annotation/json_annotation.dart';
import '../../models/user.dart';
import '../../models/meeting.dart';
import '../../models/message.dart';
import 'response_model.dart';

part 'api_client.g.dart';

/// Retrofit API 客户端接口
@RestApi()
abstract class ApiClient {
  factory ApiClient(Dio dio, {String baseUrl}) = _ApiClient;

  // ==================== 用户相关 API ====================

  /// 用户注册
  @POST('/users/register')
  Future<ApiResponse<User>> register(@Body() RegisterRequest request);

  /// 用户登录
  @POST('/users/login')
  Future<ApiResponse<LoginResponseData>> login(@Body() LoginRequest request);

  /// 获取用户信息
  @GET('/users/{userId}')
  Future<ApiResponse<User>> getUserProfile(@Path('userId') int userId);

  // ==================== 会议相关 API ====================

  /// 创建会议
  @POST('/meetings')
  Future<ApiResponse<Meeting>> createMeeting(@Body() CreateMeetingRequest request);

  /// 获取会议信息
  @GET('/meetings/{meetingId}')
  Future<ApiResponse<Meeting>> getMeeting(@Path('meetingId') int meetingId);

  /// 结束会议（仅主持人）
  @POST('/meetings/{meetingId}/end')
  Future<ApiResponse<EmptyResponse>> endMeeting(@Path('meetingId') int meetingId);

  /// 离开会议
  @POST('/meetings/leave')
  Future<ApiResponse<EmptyResponse>> leaveMeeting(@Body() Map<String, dynamic> body);

  /// 获取用户当前所在的活跃会议
  @GET('/meetings/user/active')
  Future<ApiResponse<Meeting?>> getUserActiveMeeting();

  // ==================== 邀请相关 API ====================

  /// 创建邀请码
  @POST('/meetings/{meetingId}/invitations')
  Future<ApiResponse<Invitation>> createInvitation(
    @Path('meetingId') int meetingId,
    @Body() Map<String, dynamic> body,
  );

  /// 加入会议（只需要邀请码）
  @POST('/meetings/join')
  Future<ApiResponse<JoinMeetingResponse>> joinMeeting(@Body() Map<String, dynamic> body);

  // ==================== 参与者相关 API ====================

  /// 获取参与者列表
  @GET('/meetings/{meetingId}/participants')
  Future<ApiResponse<ParticipantsResponse>> getParticipants(@Path('meetingId') int meetingId);

  /// 控制参与者的麦克风（仅主持人）
  @POST('/meetings/{meetingId}/participants/mute')
  Future<ApiResponse<EmptyResponse>> controlParticipantMute(
    @Path('meetingId') int meetingId,
    @Body() Map<String, dynamic> body,
  );

  /// 移除参会者（仅主持人）
  @POST('/meetings/{meetingId}/participants/remove')
  Future<ApiResponse<EmptyResponse>> removeParticipant(
    @Path('meetingId') int meetingId,
    @Body() Map<String, dynamic> body,
  );

  /// 转交主持人身份（仅当前主持人）
  @POST('/meetings/{meetingId}/transfer-host')
  Future<ApiResponse<EmptyResponse>> transferHost(
    @Path('meetingId') int meetingId,
    @Body() Map<String, dynamic> body,
  );

  // ==================== 消息相关 API ====================

  /// 发送消息
  @POST('/meetings/{meetingId}/messages')
  Future<ApiResponse<ChatMessage>> sendMessage(
    @Path('meetingId') int meetingId,
    @Body() SendMessageRequest request,
  );

  /// 获取消息列表
  @GET('/meetings/{meetingId}/messages')
  Future<ApiResponse<MessagesResponse>> getMessages(
    @Path('meetingId') int meetingId,
    @Query('limit') int? limit,
    @Query('before_id') int? beforeId,
  );
}

/// 登录响应数据（用于解析）
@JsonSerializable()
class LoginResponseData {
  @JsonKey(name: 'user_id')
  final int userId;
  final String username;
  final String email;
  final String nickname;
  @JsonKey(name: 'avatar_url')
  final String? avatarUrl;
  final String token;
  @JsonKey(name: 'expires_at')
  final String expiresAt;

  LoginResponseData({
    required this.userId,
    required this.username,
    required this.email,
    required this.nickname,
    this.avatarUrl,
    required this.token,
    required this.expiresAt,
  });

  factory LoginResponseData.fromJson(Map<String, dynamic> json) =>
      _$LoginResponseDataFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResponseDataToJson(this);

  /// 转换为 LoginResponse
  LoginResponse toLoginResponse() {
    return LoginResponse(
      userId: userId,
      username: username,
      email: email,
      nickname: nickname,
      avatarUrl: avatarUrl,
      token: token,
      expiresAt: expiresAt,
    );
  }
}

/// 加入会议响应
@JsonSerializable()
class JoinMeetingResponse {
  @JsonKey(name: 'meeting_id')
  final int meetingId;
  @JsonKey(name: 'meeting_uuid')
  final String meetingUuid;
  @JsonKey(name: 'meeting_title')
  final String meetingTitle;
  @JsonKey(name: 'is_active', defaultValue: true)
  final bool isActive;

  JoinMeetingResponse({
    required this.meetingId,
    required this.meetingUuid,
    required this.meetingTitle,
    required this.isActive,
  });

  factory JoinMeetingResponse.fromJson(Map<String, dynamic> json) =>
      _$JoinMeetingResponseFromJson(json);

  Map<String, dynamic> toJson() => _$JoinMeetingResponseToJson(this);

  /// 转换为 Meeting
  Meeting toMeeting() {
    return Meeting(
      id: meetingId,
      meetingId: meetingUuid,
      title: meetingTitle,
      description: '',
      hostUserId: 0,
      maxParticipants: 100,
      createdAt: DateTime.now(),
      isActive: isActive,
    );
  }
}

