/// API 配置
class ApiConfig {
  // 后端服务器地址
  static const String baseUrl = 'http://localhost:8080';
  static const String apiBaseUrl = '$baseUrl/api/v1';
  static const String wsBaseUrl = 'ws://localhost:8080/signaling/ws';
  
  // API 端点
  static const String registerEndpoint = '/users/register';
  static const String loginEndpoint = '/users/login';
  static const String userProfileEndpoint = '/users';
  static const String meetingsEndpoint = '/meetings';
  static const String invitationsEndpoint = '/meetings/{id}/invitations';
  static const String joinEndpoint = '/meetings/join';
  static const String leaveEndpoint = '/meetings/leave';
  static const String participantsEndpoint = '/meetings/{id}/participants';
  static const String messagesEndpoint = '/meetings/{id}/messages';
  static const String recordingsEndpoint = '/meetings/{id}/recordings';
}

