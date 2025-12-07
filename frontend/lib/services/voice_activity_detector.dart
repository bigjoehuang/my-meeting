import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// 语音活动检测服务
/// 用于检测当前正在说话的人
class VoiceActivityDetector {
  final Map<int, MediaStream> _participantStreams = {};
  final Map<int, RTCPeerConnection?> _participantConnections = {};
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
  /// [userId] 参与者用户ID
  /// [stream] 音频流
  /// [peerConnection] RTCPeerConnection，用于获取统计信息（可选，用于本地流时可为null）
  void addParticipantStream(int userId, MediaStream stream, {RTCPeerConnection? peerConnection}) {
    _participantStreams[userId] = stream;
    _participantConnections[userId] = peerConnection;
    _startDetection(userId, stream);
    final audioTracks = stream.getAudioTracks();
    debugPrint('✅ [语音检测] 添加参与者音频流 - 用户ID: $userId, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}, 有PeerConnection: ${peerConnection != null}');
  }
  
  /// 移除参与者的音频流
  void removeParticipantStream(int userId) {
    _stopDetection(userId);
    final stream = _participantStreams[userId];
    _participantStreams.remove(userId);
    _participantConnections.remove(userId);
    _audioLevels.remove(userId);
    
    if (_currentSpeaker == userId) {
      _currentSpeaker = null;
      _speakingController.add(null);
      debugPrint('🔇 [语音检测] 移除说话者 - 用户ID: $userId');
    }
    
    debugPrint('✅ [语音检测] 移除参与者音频流 - 用户ID: $userId, 流ID: ${stream?.id ?? "未知"}');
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
      final peerConnection = _participantConnections[userId];
      final audioLevel = await _estimateAudioLevel(stream, audioTrack, peerConnection);
      final previousLevel = _audioLevels[userId] ?? 0.0;
      _audioLevels[userId] = audioLevel;
      
      // 记录音频级别变化（仅在显著变化时记录，避免日志过多）
      if ((audioLevel - previousLevel).abs() > 0.01) {
        debugPrint('🎤 [语音检测] 检测到音频级别 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold');
      }
      
      if (audioLevel > _speakingThreshold) {
        // 检测到说话，输出日志
        debugPrint('🗣️ [语音检测] 检测到说话 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold');
        _updateSpeakingStatus(userId, true);
      } else {
        _updateSpeakingStatus(userId, false);
      }
    } catch (e) {
      debugPrint('❌ [语音检测] 检测音频级别失败 - 用户ID: $userId, 错误: $e');
    }
  }
  
  /// 估算音频级别
  /// 使用WebRTC的统计API获取真实的音频能量
  /// [stream] 音频流
  /// [audioTrack] 音频轨道
  /// [peerConnection] RTCPeerConnection，用于获取统计信息（可选）
  Future<double> _estimateAudioLevel(
    MediaStream stream,
    MediaStreamTrack audioTrack,
    RTCPeerConnection? peerConnection,
  ) async {
    try {
      if (!audioTrack.enabled) return 0.0;
      
      // 如果有 RTCPeerConnection，尝试使用统计API获取真实的音频级别
      if (peerConnection != null) {
        try {
          final audioLevel = await _getAudioLevelFromStats(peerConnection, audioTrack);
          if (audioLevel > 0.0) {
            return audioLevel;
          }
        } catch (e) {
          debugPrint('通过统计API获取音频级别失败，使用降级方案: $e');
        }
      }
      
      // 降级方案：基于轨道状态估算
      // 如果轨道启用且流存在，返回一个小的非零值，表示可能有声音
      // 注意：这不是真实的音频级别，只是一个占位值
      // 实际应用中，应该通过统计API获取真实值
      return 0.005; // 返回一个小的非零值，表示可能有声音但不确定
    } catch (e) {
      debugPrint('估算音频级别失败: $e');
      return 0.0;
    }
  }
  
  /// 使用WebRTC统计API获取音频能量
  /// [peerConnection] RTCPeerConnection
  /// [track] 音频轨道
  Future<double> _getAudioLevelFromStats(
    RTCPeerConnection peerConnection,
    MediaStreamTrack track,
  ) async {
    try {
      // 获取统计信息
      final stats = await peerConnection.getStats(track);
      
      // 查找音频输入/输出统计
      // stats是List<StatsReport>，需要遍历查找
      for (var report in stats) {
        // 查找媒体源统计（本地音频）或远程入站RTP统计（远程音频）
        if (report.type == 'media-source' || 
            report.type == 'remote-inbound-rtp' ||
            report.type == 'inbound-rtp') {
          // 尝试获取audioLevel（标准化值，0-1之间）
          if (report.values.containsKey('audioLevel')) {
            final level = report.values['audioLevel'];
            if (level is num) {
              return level.toDouble();
            }
          }
          
          // 尝试获取totalAudioEnergy（总音频能量）
          if (report.values.containsKey('totalAudioEnergy')) {
            final energy = report.values['totalAudioEnergy'];
            if (energy is num) {
              // 将能量转换为级别（需要根据实际情况调整）
              // 这里使用一个简单的转换：能量值通常很大，需要归一化
              final normalizedLevel = (energy.toDouble() / 1000000.0).clamp(0.0, 1.0);
              return normalizedLevel;
            }
          }
          
          // 尝试获取totalSamplesDuration（总采样时长）和totalSamples（总采样数）
          // 这些可以用来估算音频活动
          if (report.values.containsKey('totalSamplesDuration') &&
              report.values.containsKey('totalSamples')) {
            final duration = report.values['totalSamplesDuration'];
            final samples = report.values['totalSamples'];
            if (duration is num && samples is num && duration.toDouble() > 0) {
              // 基于采样率估算活动级别
              final activityLevel = (samples.toDouble() / duration.toDouble()).clamp(0.0, 1.0);
              return activityLevel * 0.1; // 缩放因子，需要根据实际情况调整
            }
          }
        }
      }
    } catch (e) {
      debugPrint('获取音频统计失败: $e');
    }
    return 0.0;
  }
  
  /// 更新说话状态
  void _updateSpeakingStatus(int userId, bool isSpeaking) {
    if (isSpeaking) {
      // 如果这个人在说话，更新当前说话者
      if (_currentSpeaker != userId) {
        final previousSpeaker = _currentSpeaker;
        _currentSpeaker = userId;
        _speakingController.add(userId);
        debugPrint('🗣️ [语音检测] 侦测到语音 - 用户ID: $userId, 音频级别: ${_audioLevels[userId]?.toStringAsFixed(4) ?? "0.0000"}${previousSpeaker != null ? ", 上一个说话者: $previousSpeaker" : ""}');
      }
      
      // 重置静音定时器
      _silenceTimer?.cancel();
      _silenceTimer = Timer(_silenceTimeout, () {
        // 超时后清除说话者
        if (_currentSpeaker == userId) {
          _currentSpeaker = null;
          _speakingController.add(null);
          debugPrint('🔇 [语音检测] 说话者静音超时 - 用户ID: $userId, 超时时间: ${_silenceTimeout.inMilliseconds}ms');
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
            debugPrint('🔇 [语音检测] 说话者停止说话 - 用户ID: $userId, 超时时间: ${_silenceTimeout.inMilliseconds}ms');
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
    _participantConnections.clear();
    _audioLevels.clear();
    _silenceTimer?.cancel();
    _currentSpeaker = null;
    _speakingController.close();
  }
}

