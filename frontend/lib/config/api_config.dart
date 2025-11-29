/// API 配置
class ApiConfig {
  // 后端服务器地址
  // 注意：在 iPhone 上测试时，需要将 localhost 替换为 Mac 的 IP 地址
  // 例如：http://192.168.0.108:8080
  // 获取 Mac IP 地址：ifconfig | grep "inet " | grep -v 127.0.0.1
  static const String baseUrl = 'http://192.168.0.108:8080';
  static const String apiBaseUrl = '$baseUrl/api/v1';
  static const String wsBaseUrl = 'ws://192.168.0.108:8080/signaling/ws';
  
  // 用于 iPhone 测试的配置（取消注释并替换为你的 Mac IP 地址）
  // static const String baseUrl = 'http://192.168.0.108:8080';
  // static const String apiBaseUrl = '$baseUrl/api/v1';
  // static const String wsBaseUrl = 'ws://192.168.0.108:8080/signaling/ws';
  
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
  static const String userActiveMeetingEndpoint = '/meetings/user/active';
}

