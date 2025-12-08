/// API 配置
class ApiConfig {
  // 默认后端服务器地址
  // 注意：在 iPhone 上测试时，需要将 localhost 替换为 Mac 的 IP 地址
  // 例如：http://192.168.0.108:8080
  // 获取 Mac IP 地址：ifconfig | grep "inet " | grep -v 127.0.0.1
  static const String defaultBaseUrl = 'http://192.168.0.39:8080';

  // 当前服务器地址（从设置中读取，如果未设置则使用默认值）
  static String _baseUrl = defaultBaseUrl;

  /// 设置服务器基础地址
  static void setBaseUrl(String baseUrl) {
    _baseUrl = baseUrl;
  }

  /// 获取服务器基础地址
  static String get baseUrl => _baseUrl;

  /// 获取 API 基础地址
  static String get apiBaseUrl => '$baseUrl/api/v1';

  /// 获取 WebSocket 基础地址
  static String get wsBaseUrl {
    // 将 http:// 或 https:// 转换为 ws:// 或 wss://
    if (_baseUrl.startsWith('https://')) {
      return '${_baseUrl.replaceFirst('https://', 'wss://')}/signaling/ws';
    } else {
      return '${_baseUrl.replaceFirst('http://', 'ws://')}/signaling/ws';
    }
  }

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

  // 结束会议（主持人专用）
  static String endMeetingEndpoint(int meetingId) => '/meetings/$meetingId/end';
  static String controlParticipantMuteEndpoint(int meetingId) =>
      '/meetings/$meetingId/participants/mute';
  static String removeParticipantEndpoint(int meetingId) =>
      '/meetings/$meetingId/participants/remove';
  static String transferHostEndpoint(int meetingId) =>
      '/meetings/$meetingId/transfer-host';
}
