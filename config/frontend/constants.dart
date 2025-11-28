/// 前端配置常量
class AppConfig {
  static const String apiUrl = 'http://localhost:8080/api/v1';
  static const String signalingUrl = 'ws://localhost:8080/signaling/ws';
  static const String turnServer = '';

  // 应用名称
  static const String appName = 'Meeting App';

  // 默认会议室最大人数
  static const int defaultMaxParticipants = 100;
}
