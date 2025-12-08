import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// 语音活动检测服务
/// 用于检测当前正在说话的人
class VoiceActivityDetector {
  final Map<int, MediaStream> _participantStreams = {};
  final Map<int, RTCPeerConnection?> _participantConnections = {};
  final Map<int, Timer> _detectionTimers = {};
  final Map<int, double> _audioLevels = {};
  
  // 正在检测的用户（避免并行检测）
  final Set<int> _detectingUsers = {};
  
  // 说话者状态流
  final _speakingController = StreamController<int?>.broadcast();
  Stream<int?> get speakingStream => _speakingController.stream;
  
  // 当前说话者
  int? _currentSpeaker;
  
  // 检测参数
  static const double _speakingThreshold = 0.005; // 说话阈值（音量）- 降低阈值以提高灵敏度
  static const Duration _detectionInterval = Duration(milliseconds: 100); // 检测间隔
  static const Duration _silenceTimeout = Duration(milliseconds: 500); // 静音超时（停止说话后多久清除）
  
  Timer? _silenceTimer;
  
  // 记录哪些用户已经输出过空轨道警告（避免重复日志）
  final Set<int> _emptyTrackWarnedUsers = {};
  
  /// 添加参与者的音频流
  /// [userId] 参与者用户ID
  /// [stream] 音频流
  /// [peerConnection] RTCPeerConnection，用于获取统计信息（可选，用于本地流时可为null）
  void addParticipantStream(int userId, MediaStream stream, {RTCPeerConnection? peerConnection}) {
    debugPrint('addParticipantStream');

    // 检查是否已有该用户的流
    final existingStream = _participantStreams[userId];
    if (existingStream != null && existingStream.id != stream.id) {
      debugPrint('🔄 [语音检测] 更新参与者的流 - 用户ID: $userId, 旧流ID: ${existingStream.id}, 新流ID: ${stream.id}');
      _stopDetection(userId);
    }
    
    _participantStreams[userId] = stream;
    _participantConnections[userId] = peerConnection;
    
    final audioTracks = stream.getAudioTracks();
    final allTracks = stream.getTracks();
    
    debugPrint('✅ [语音检测] 添加参与者音频流 - 用户ID: $userId, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}, 总轨道数: ${allTracks.length}, 有PeerConnection: ${peerConnection != null}');
    
    // 如果流中没有音频轨道，输出详细信息
    if (audioTracks.isEmpty) {
      debugPrint('⚠️ [语音检测] 警告：添加的流中没有音频轨道 - 用户ID: $userId, 流ID: ${stream.id}');
      if (allTracks.isNotEmpty) {
        debugPrint('⚠️ [语音检测] 流中的轨道类型: ${allTracks.map((t) => t.kind).join(", ")}');
      } else {
        debugPrint('⚠️ [语音检测] 流中完全没有轨道！');
      }
    } else {
      // 清除之前的空轨道警告（如果有）
      _emptyTrackWarnedUsers.remove(userId);
    }
    
    _startDetection(userId, stream);
  }
  
  /// 移除参与者的音频流
  void removeParticipantStream(int userId) {
    _stopDetection(userId);
    final stream = _participantStreams[userId];
    _participantStreams.remove(userId);
    _participantConnections.remove(userId);
    _audioLevels.remove(userId);
    _emptyTrackWarnedUsers.remove(userId); // 清除警告标记
    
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
    
    // 在开始检测前，验证流中是否有音频轨道
    final audioTracks = stream.getAudioTracks();
    if (audioTracks.isEmpty) {
      debugPrint('⚠️ [语音检测] 无法开始检测：流中没有音频轨道 - 用户ID: $userId, 流ID: ${stream.id}');
      return;
    }
    
    final timer = Timer.periodic(_detectionInterval, (timer) {
      // 每次检测时，使用存储的流对象（可能是更新的）
      final currentStream = _participantStreams[userId];
      if (currentStream != null) {
        _detectAudioLevel(userId, currentStream);
      } else {
        debugPrint('⚠️ [语音检测] 流对象已不存在，停止检测 - 用户ID: $userId');
        _stopDetection(userId);
        timer.cancel(); // 确保定时器被取消
      }
    });
    
    _detectionTimers[userId] = timer;
    debugPrint('✅ [语音检测] 开始检测定时器 - 用户ID: $userId, 检测间隔: ${_detectionInterval.inMilliseconds}ms');
  }
  
  /// 停止检测指定参与者的语音活动
  void _stopDetection(int userId) {
    final timer = _detectionTimers[userId];
    if (timer != null) {
      timer.cancel();
      _detectionTimers.remove(userId);
      debugPrint('🛑 [语音检测] 停止检测定时器 - 用户ID: $userId');
    }
    // 清除检测标志
    _detectingUsers.remove(userId);
  }
  
  /// 检测音频级别
  void _detectAudioLevel(int userId, MediaStream stream) async {
    // 避免并行检测：如果该用户正在检测，跳过本次检测
    if (_detectingUsers.contains(userId)) {
      debugPrint('⏭️ [语音检测] 跳过检测（正在检测中） - 用户ID: $userId');
      return;
    }
    
    debugPrint('🎤 [语音检测] 开始检测音频级别 - 用户ID: $userId, 流ID: ${stream.id}');
    
    // 标记为正在检测
    _detectingUsers.add(userId);
    
    // 确保在异常情况下也能清除检测标志
    bool detectionCompleted = false;
    
    try {
      // 首先验证流对象是否仍然有效
      // 检查存储的流对象和传入的流对象是否是同一个
      final storedStream = _participantStreams[userId];
      if (storedStream != stream) {
        // 使用存储的流对象（可能是更新的）
        if (storedStream == null) {
          // 如果存储的流也为空，直接返回
          debugPrint('⚠️ [语音检测] 存储的流对象也为空，停止检测 - 用户ID: $userId');
          return;
        }
        // 使用存储的流对象继续检测（不递归调用，避免并行问题）
        stream = storedStream;
      }
      
      final audioTracks = stream.getAudioTracks();
      
      // 🔍 调试断点：可以在这里设置断点来检查 audioTracks 为什么为空
      // 在 VS Code 中，点击行号左侧设置断点，或添加 debugger() 语句
      // debugger(when: audioTracks.isEmpty); // 只在 audioTracks 为空时暂停
      if (audioTracks.isEmpty) {
        // 只在第一次检测到空轨道时输出警告，避免大量重复日志
        if (!_emptyTrackWarnedUsers.contains(userId)) {
          _emptyTrackWarnedUsers.add(userId);
          debugPrint('⚠️ [语音检测] 流中没有音频轨道 - 用户ID: $userId, 流ID: ${stream.id}');
          debugPrint('⚠️ [语音检测] 流中的所有轨道: ${stream.getTracks().map((t) => "${t.kind}:${t.id}").join(", ")}');
          debugPrint('⚠️ [语音检测] 这可能是因为：1) 流中的音频轨道被移除 2) 流对象发生了变化 3) 这是视频流而不是音频流');
          
          // 尝试从流中获取所有轨道，看看是否有轨道但类型不对
          final allTracks = stream.getTracks();
          if (allTracks.isNotEmpty) {
            debugPrint('⚠️ [语音检测] 流中有 ${allTracks.length} 个轨道，但没有音频轨道');
            for (var track in allTracks) {
              debugPrint('⚠️ [语音检测] 轨道详情 - 类型: ${track.kind}, ID: ${track.id}, 标签: ${track.label}, 已启用: ${track.enabled}');
            }
          } else {
            debugPrint('⚠️ [语音检测] 流中完全没有轨道！这可能表示流对象已失效');
          }
        }
        return;
      }
      
      // 如果之前警告过但现在有轨道了，清除警告标记
      if (_emptyTrackWarnedUsers.contains(userId)) {
        _emptyTrackWarnedUsers.remove(userId);
        debugPrint('✅ [语音检测] 流中现在有音频轨道了 - 用户ID: $userId, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}');
      }
      
      final audioTrack = audioTracks.first;
      
      // 检查轨道是否启用（未静音）
      if (!audioTrack.enabled) {
        _audioLevels[userId] = 0.0;
        _updateSpeakingStatus(userId, false);
        return;
      }
      
      // 获取音频级别
      final peerConnection = _participantConnections[userId];
      debugPrint('🎤 [语音检测] 准备获取音频级别 - 用户ID: $userId, 有PeerConnection: ${peerConnection != null}, 轨道ID: ${audioTrack.id}, 轨道已启用: ${audioTrack.enabled}');
      final audioLevel = await _estimateAudioLevel(stream, audioTrack, peerConnection);
      final previousLevel = _audioLevels[userId] ?? 0.0;
      _audioLevels[userId] = audioLevel;
      
      debugPrint('🎤 [语音检测] 音频级别检测完成 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold, 是否说话: ${audioLevel > _speakingThreshold}, 之前级别: ${previousLevel.toStringAsFixed(4)}');

      // 记录音频级别显著变化（超过阈值或从说话变为静音）
      final wasSpeaking = previousLevel > _speakingThreshold;
      final isSpeaking = audioLevel > _speakingThreshold;
      
      if (wasSpeaking != isSpeaking || (audioLevel - previousLevel).abs() > 0.01) {
        debugPrint('🎤 [语音检测] 音频级别变化 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold, 状态: ${isSpeaking ? "说话中" : "静音"}');
      }
      
      if (audioLevel > _speakingThreshold) {
        // 检测到说话，输出日志
        if (!wasSpeaking) {
          debugPrint('🗣️ [语音检测] 检测到说话 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold');
        }
        _updateSpeakingStatus(userId, true);
      } else {
        if (wasSpeaking) {
          debugPrint('🔇 [语音检测] 停止说话 - 用户ID: $userId, 音频级别: ${audioLevel.toStringAsFixed(4)}, 阈值: $_speakingThreshold');
        }
        _updateSpeakingStatus(userId, false);
      }
      
      detectionCompleted = true;
    } catch (e, stackTrace) {
      debugPrint('❌ [语音检测] 检测音频级别失败 - 用户ID: $userId, 错误: $e');
      debugPrint('❌ [语音检测] 堆栈: $stackTrace');
      // 即使发生异常，也要确保检测标志被清除
      detectionCompleted = true;
    } finally {
      // 清除检测标志，允许下次检测
      if (_detectingUsers.contains(userId)) {
        _detectingUsers.remove(userId);
        if (!detectionCompleted) {
          debugPrint('⚠️ [语音检测] 检测未正常完成，但已清除检测标志 - 用户ID: $userId');
        }
      }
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
          // 如果统计API返回0，说明没有声音，直接返回0（不使用降级方案）
          // 如果统计API返回大于0的值，说明有声音，返回该值
          if (audioLevel > 0.0) {
            // 成功获取到音频级别（有声音）
            return audioLevel;
          } else {
            // 统计API返回0，说明没有声音，直接返回0
            // 注意：这里不使用降级方案，因为0表示真实没有声音
            return 0.0;
          }
        } catch (e) {
          // 统计API获取失败（抛出异常），使用降级方案
          debugPrint('❌ [语音检测] 通过统计API获取音频级别失败，使用降级方案 - 错误: $e');
          // 降级方案：基于轨道状态估算
          // 注意：这是一个临时方案，应该通过统计API获取真实值
          // 如果轨道启用且流存在，假设可能有声音，返回一个略高于阈值的值
          // 但这会导致即使不说话也会显示在说话，所以应该尽量使用统计API
          // 返回略高于阈值的值，确保能够触发说话检测（但这不是真实的音频级别）
          const fallbackLevel = _speakingThreshold * 1.5; // 返回略高于阈值的值（0.0075）
          debugPrint('⚠️ [语音检测] 使用降级方案 - 返回级别: ${fallbackLevel.toStringAsFixed(4)}（这不是真实的音频级别）');
          return fallbackLevel;
        }
      } else {
        // PeerConnection为null，无法使用统计API，使用降级方案
        debugPrint('⚠️ [语音检测] PeerConnection为null，无法使用统计API，使用降级方案');
        const fallbackLevel = _speakingThreshold * 1.5; // 返回略高于阈值的值（0.0075）
        debugPrint('⚠️ [语音检测] 使用降级方案 - 返回级别: ${fallbackLevel.toStringAsFixed(4)}（这不是真实的音频级别）');
        return fallbackLevel;
      }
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
      
      debugPrint('📊 [语音检测] 获取统计信息 - 统计报告数量: ${stats.length}, 轨道ID: ${track.id}');
      
      // 查找音频输入/输出统计
      // stats是List<StatsReport>，需要遍历查找
      for (var report in stats) {
        debugPrint('📊 [语音检测] 检查统计报告 - 类型: ${report.type}, ID: ${report.id}');
        
        // 对于本地音频，查找 media-source 类型
        // 对于远程音频，查找 inbound-rtp 或 remote-inbound-rtp 类型
        if (report.type == 'media-source') {
          // 本地音频源统计
          debugPrint('📊 [语音检测] 找到 media-source 统计 - 报告ID: ${report.id}');
          debugPrint('📊 [语音检测] 统计报告包含的键: ${report.values.keys.toList()}');
          
          // 尝试获取audioLevel（标准化值，0-1之间）
          if (report.values.containsKey('audioLevel')) {
            final level = report.values['audioLevel'];
            if (level is num) {
              final audioLevel = level.toDouble();
              debugPrint('✅ [语音检测] 从统计API获取audioLevel - 值: ${audioLevel.toStringAsFixed(4)}');
              return audioLevel;
            }
          }
          
          // 尝试获取totalAudioEnergy（总音频能量）
          if (report.values.containsKey('totalAudioEnergy')) {
            final energy = report.values['totalAudioEnergy'];
            if (energy is num) {
              // 将能量转换为级别（需要根据实际情况调整）
              // 能量值通常很大，需要归一化
              // 使用对数缩放来更好地反映音频级别
              final energyValue = energy.toDouble();
              if (energyValue > 0) {
                // 使用对数缩放：log10(energy + 1) / 10
                final normalizedLevel = (math.log(energyValue + 1) / math.ln10 / 10).clamp(0.0, 1.0);
                debugPrint('✅ [语音检测] 从统计API获取totalAudioEnergy - 能量: $energyValue, 归一化级别: ${normalizedLevel.toStringAsFixed(4)}');
                return normalizedLevel;
              }
            }
          }
          
          // 尝试获取totalSamplesDuration（总采样时长）和totalSamples（总采样数）
          if (report.values.containsKey('totalSamplesDuration') &&
              report.values.containsKey('totalSamples')) {
            final duration = report.values['totalSamplesDuration'];
            final samples = report.values['totalSamples'];
            if (duration is num && samples is num && duration.toDouble() > 0) {
              // 基于采样率估算活动级别
              final activityLevel = (samples.toDouble() / duration.toDouble()).clamp(0.0, 1.0);
              final scaledLevel = activityLevel * 0.1; // 缩放因子，需要根据实际情况调整
              debugPrint('✅ [语音检测] 从统计API获取采样活动 - 活动级别: ${activityLevel.toStringAsFixed(4)}, 缩放后: ${scaledLevel.toStringAsFixed(4)}');
              return scaledLevel;
            }
          }
        } else if (report.type == 'inbound-rtp' || report.type == 'remote-inbound-rtp') {
          // 远程音频统计
          debugPrint('📊 [语音检测] 找到 ${report.type} 统计 - 报告ID: ${report.id}');
          debugPrint('📊 [语音检测] 统计报告包含的键: ${report.values.keys.toList()}');
          
          // 尝试获取audioLevel
          if (report.values.containsKey('audioLevel')) {
            final level = report.values['audioLevel'];
            if (level is num) {
              final audioLevel = level.toDouble();
              debugPrint('✅ [语音检测] 从统计API获取远程audioLevel - 值: ${audioLevel.toStringAsFixed(4)}');
              return audioLevel;
            }
          }
        }
      }
      
      debugPrint('⚠️ [语音检测] 统计API中未找到音频级别信息 - 已检查 ${stats.length} 个统计报告, 轨道ID: ${track.id}');
      // 输出所有统计报告的类型，帮助调试
      if (stats.isNotEmpty) {
        final reportTypes = stats.map((r) => r.type).toSet().toList();
        debugPrint('⚠️ [语音检测] 统计报告类型: ${reportTypes.join(", ")}');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [语音检测] 获取音频统计失败 - 轨道ID: ${track.id}, 错误: $e');
      debugPrint('❌ [语音检测] 堆栈: $stackTrace');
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
    _detectingUsers.clear();
    _silenceTimer?.cancel();
    _currentSpeaker = null;
    _speakingController.close();
  }
}

