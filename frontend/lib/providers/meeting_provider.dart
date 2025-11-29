import 'package:flutter/foundation.dart';
import '../models/meeting.dart';
import '../services/api_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';

/// 会议状态管理
class MeetingProvider with ChangeNotifier {
  final ApiService _apiService;
  final SignalingService _signalingService;
  final WebRTCService _webrtcService;

  MeetingProvider(this._apiService, this._signalingService, this._webrtcService);

  // 公开访问服务（用于界面直接使用）
  SignalingService get signalingService => _signalingService;
  WebRTCService get webrtcService => _webrtcService;

  Meeting? _currentMeeting;
  bool _isLoading = false;
  String? _error;
  bool _isInMeeting = false;

  Meeting? get currentMeeting => _currentMeeting;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isInMeeting => _isInMeeting;

  /// 创建会议
  Future<Meeting?> createMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final meeting = await _apiService.createMeeting(
        CreateMeetingRequest(
          title: title,
          description: description,
          maxParticipants: maxParticipants,
        ),
      );

      _currentMeeting = meeting;
      _isLoading = false;
      notifyListeners();
      return meeting;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// 创建会议并自动加入（用于创建会议后直接进入）
  Future<bool> createAndJoinMeeting(String title, {String description = '', int maxParticipants = 100}) async {
    final meeting = await createMeeting(title, description: description, maxParticipants: maxParticipants);
    if (meeting == null) {
      return false;
    }

    // 自动加入会议
    try {
      // 先连接信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 初始化 WebRTC
      await _webrtcService.initialize();
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 创建并发送 offer
      await _webrtcService.createOffer();
      
      _isInMeeting = true;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// 加入会议
  Future<bool> joinMeeting(int meetingId, String inviteCode) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // 先通过 API 加入会议
      await _apiService.joinMeeting(meetingId, inviteCode);

      // 获取会议信息
      final meeting = await _apiService.getMeeting(meetingId);
      _currentMeeting = meeting;

      // 连接到信令服务器
      await _signalingService.connect(meeting.meetingId);
      
      // 等待连接建立
      await Future.delayed(const Duration(milliseconds: 500));

      // 初始化 WebRTC
      await _webrtcService.initialize();
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));

      // 创建并发送 offer
      await _webrtcService.createOffer();

      _isInMeeting = true;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// 离开会议
  Future<void> leaveMeeting() async {
    await _webrtcService.dispose();
    await _signalingService.disconnect();
    _currentMeeting = null;
    _isInMeeting = false;
    notifyListeners();
  }

  /// 切换静音
  Future<void> toggleMute() async {
    await _webrtcService.toggleMute();
    notifyListeners();
  }

  /// 切换视频
  Future<void> toggleVideo() async {
    await _webrtcService.toggleVideo();
    notifyListeners();
  }

  /// 切换摄像头
  Future<void> switchCamera() async {
    await _webrtcService.switchCamera();
    notifyListeners();
  }

  bool get isMuted => _webrtcService.isMuted;
  bool get isVideoOn => _webrtcService.isVideoOn;
}

