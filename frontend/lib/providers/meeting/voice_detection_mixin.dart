import 'package:flutter/foundation.dart';
import '../../services/webrtc_service.dart';
import '../../services/voice_activity_detector.dart';

/// 语音检测混入
/// 提供语音活动检测功能
mixin VoiceDetectionMixin on ChangeNotifier {
  // 当前说话者
  int? _currentSpeaker;
  int? get currentSpeaker => _currentSpeaker;

  // 语音检测器
  final VoiceActivityDetector _voiceDetector = VoiceActivityDetector();
  VoiceActivityDetector get voiceDetector => _voiceDetector;

  /// 设置语音活动检测
  void setupVoiceDetection(WebRTCService webrtcService) {
    // 监听远程流变化
    webrtcService.remoteStreamsStream.listen((streams) {
      // 当有新的远程流时，尝试将其添加到语音检测器
      // 注意：需要将流与参与者ID关联
      // 由于WebRTC流不直接包含用户ID，我们需要通过其他方式关联
      // 这里暂时使用一个简化的方法
    });
    
    // 监听说话者变化
    _voiceDetector.speakingStream.listen((speakingUserId) {
      _currentSpeaker = speakingUserId;
      notifyListeners();
    });
  }
}



