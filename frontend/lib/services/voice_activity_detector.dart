import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// 语音活动检测服务
/// 用于检测当前正在说话的人
class VoiceActivityDetector {
  final Map<int, MediaStream> _participantStreams = {};
  final Map<int, Timer> _detectionTimers = {};
  final Map<int, double> _audioLevels = {};
  
  // 说话者状态流
  final _speakingController = StreamController<int?>.broadcast();
  Stream<int?> get speakingStream => _speakingController.stream;
  
  // 当前说话者
  int? _currentSpeaker;
  
  // 检测参数
  static const double _speakingThreshold = 0.01; // 说话阈值（音量）
  static const Duration _detectionInterval = Duration(milliseconds: 100); // 检测间隔
  static const Duration _silenceTimeout = Duration(milliseconds: 500); // 静音超时（停止说话后多久清除）
  
  Timer? _silenceTimer;
  
  /// 添加参与者的音频流
  void addParticipantStream(int userId, MediaStream stream) {
    _participantStreams[userId] = stream;
    _startDetection(userId, stream);
  }
  
  /// 移除参与者的音频流
  void removeParticipantStream(int userId) {
    _stopDetection(userId);
    _participantStreams.remove(userId);
    _audioLevels.remove(userId);
    
    if (_currentSpeaker == userId) {
      _currentSpeaker = null;
      _speakingController.add(null);
    }
  }
  
  /// 开始检测指定参与者的语音活动
  void _startDetection(int userId, MediaStream stream) {
    _stopDetection(userId); // 先停止旧的检测
    
    final timer = Timer.periodic(_detectionInterval, (_) {
      _detectAudioLevel(userId, stream);
    });
    
    _detectionTimers[userId] = timer;
  }
  
  /// 停止检测指定参与者的语音活动
  void _stopDetection(int userId) {
    _detectionTimers[userId]?.cancel();
    _detectionTimers.remove(userId);
  }
  
  /// 检测音频级别
  void _detectAudioLevel(int userId, MediaStream stream) async {
    try {
      final audioTracks = stream.getAudioTracks();
      if (audioTracks.isEmpty) return;
      
      final audioTrack = audioTracks.first;
      
      // 检查轨道是否启用（未静音）
      if (!audioTrack.enabled) {
        _audioLevels[userId] = 0.0;
        _updateSpeakingStatus(userId, false);
        return;
      }
      
      // 获取音频级别
      final audioLevel = await _estimateAudioLevel(stream);
      _audioLevels[userId] = audioLevel;
      
      if (audioLevel > _speakingThreshold) {
        _updateSpeakingStatus(userId, true);
      } else {
        _updateSpeakingStatus(userId, false);
      }
    } catch (e) {
      debugPrint('检测音频级别失败: $e');
    }
  }
  
  /// 估算音频级别
  /// 使用WebRTC的统计API获取真实的音频能量
  Future<double> _estimateAudioLevel(MediaStream stream) async {
    try {
      final audioTracks = stream.getAudioTracks();
      if (audioTracks.isEmpty) return 0.0;
      
      final audioTrack = audioTracks.first;
      if (!audioTrack.enabled) return 0.0;
      
      // 尝试使用WebRTC的getStats API获取音频统计信息
      // 注意：这需要RTCPeerConnection，但我们可以通过track的id来获取
      // 由于flutter_webrtc的限制，这里使用一个简化的方法
      
      // 实际实现中，应该通过RTCPeerConnection.getStats()获取audioLevel
      // 这里暂时返回一个基于流状态的估算值
      
      // 检查流是否活跃（简化判断）
      // 如果流存在且轨道启用，认为可能有声音
      // 实际应该通过统计API获取真实的音频能量
      return 0.0; // 默认返回0，需要实际实现
    } catch (e) {
      debugPrint('估算音频级别失败: $e');
      return 0.0;
    }
  }
  
  // 使用WebRTC统计API获取音频能量（需要RTCPeerConnection）
  // 注意：此方法当前未使用，保留以备将来需要
  // Future<double> _getAudioLevelFromStats(RTCPeerConnection peerConnection, MediaStreamTrack track) async {
  //   try {
  //     // 获取统计信息
  //     final stats = await peerConnection.getStats(track);
  //     
  //     // 查找音频输入/输出统计
  //     // stats是List<StatsReport>，直接遍历
  //     for (var report in stats) {
  //       if (report.type == 'media-source' || report.type == 'remote-inbound-rtp') {
  //         // 尝试获取audioLevel或类似指标
  //         // 注意：不同浏览器的统计API可能不同
  //         if (report.values.containsKey('audioLevel')) {
  //           final level = report.values['audioLevel'];
  //           if (level is num) {
  //             return level.toDouble();
  //           }
  //         }
  //       }
  //     }
  //   } catch (e) {
  //     debugPrint('获取音频统计失败: $e');
  //   }
  //   return 0.0;
  // }
  
  /// 更新说话状态
  void _updateSpeakingStatus(int userId, bool isSpeaking) {
    if (isSpeaking) {
      // 如果这个人在说话，更新当前说话者
      if (_currentSpeaker != userId) {
        _currentSpeaker = userId;
        _speakingController.add(userId);
      }
      
      // 重置静音定时器
      _silenceTimer?.cancel();
      _silenceTimer = Timer(_silenceTimeout, () {
        // 超时后清除说话者
        if (_currentSpeaker == userId) {
          _currentSpeaker = null;
          _speakingController.add(null);
        }
      });
    } else {
      // 如果当前说话者停止说话，延迟清除
      if (_currentSpeaker == userId) {
        _silenceTimer?.cancel();
        _silenceTimer = Timer(_silenceTimeout, () {
          if (_currentSpeaker == userId) {
            _currentSpeaker = null;
            _speakingController.add(null);
          }
        });
      }
    }
  }
  
  /// 获取当前说话者
  int? get currentSpeaker => _currentSpeaker;
  
  /// 获取指定参与者的音频级别
  double getAudioLevel(int userId) {
    return _audioLevels[userId] ?? 0.0;
  }
  
  /// 清理资源
  void dispose() {
    for (var timer in _detectionTimers.values) {
      timer.cancel();
    }
    _detectionTimers.clear();
    _participantStreams.clear();
    _audioLevels.clear();
    _silenceTimer?.cancel();
    _currentSpeaker = null;
    _speakingController.close();
  }
}

