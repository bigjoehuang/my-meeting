import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../utils/app_logger.dart';

/// 音频播放状态
enum AudioPlaybackStatus {
  /// 未初始化
  notInitialized,
  
  /// 正在初始化
  initializing,
  
  /// 播放中
  playing,
  
  /// 播放失败
  failed,
  
  /// 已停止
  stopped,
}

/// 音频播放质量监控器
/// 
/// 用于监控远程音频流的播放状态、音量和播放失败重试
class AudioPlaybackMonitor {
  /// 音频流
  final MediaStream stream;
  
  /// 用户ID
  final int userId;
  
  /// PeerConnection（用于获取统计信息）
  final RTCPeerConnection? peerConnection;
  
  /// 监控定时器
  Timer? _monitorTimer;
  
  /// 重试定时器
  Timer? _retryTimer;
  
  /// 当前播放状态
  AudioPlaybackStatus _status = AudioPlaybackStatus.notInitialized;
  
  /// 当前音频音量（0.0 - 1.0）
  double _audioLevel = 0.0;
  
  /// 连续失败次数
  int _consecutiveFailures = 0;
  
  /// 最大重试次数
  static const int _maxRetries = 3;
  
  /// 监控间隔
  static const Duration _monitorInterval = Duration(seconds: 2);
  
  /// 重试延迟
  static const Duration _retryDelay = Duration(seconds: 5);
  
  /// 播放失败阈值（连续多少次检测失败才认为播放失败）
  static const int _failureThreshold = 3;
  
  /// 状态变化回调
  final void Function(AudioPlaybackStatus status)? onStatusChanged;
  
  /// 音量变化回调
  final void Function(double level)? onVolumeChanged;
  
  /// 播放失败回调
  final Future<bool> Function()? onPlaybackFailed;
  
  /// 是否正在监控
  bool get isMonitoring => _monitorTimer != null && _monitorTimer!.isActive;
  
  /// 当前播放状态
  AudioPlaybackStatus get status => _status;
  
  /// 当前音频音量
  double get audioLevel => _audioLevel;
  
  /// 连续失败次数
  int get consecutiveFailures => _consecutiveFailures;
  
  /// 创建音频播放质量监控器
  AudioPlaybackMonitor({
    required this.stream,
    required this.userId,
    this.peerConnection,
    this.onStatusChanged,
    this.onVolumeChanged,
    this.onPlaybackFailed,
  });
  
  /// 开始监控
  void startMonitoring() {
    if (isMonitoring) {
      AppLogger.warning('监控已在运行中 - 用户ID: $userId', tag: '音频播放监控');
      return;
    }
    
    AppLogger.audio('开始监控音频播放 - 用户ID: $userId, 流ID: ${stream.id}', tag: '音频播放监控');
    
    _status = AudioPlaybackStatus.initializing;
    _notifyStatusChanged();
    
    // 立即执行一次检查
    _checkPlaybackStatus();
    
    // 启动定期监控
    _monitorTimer = Timer.periodic(_monitorInterval, (_) {
      _checkPlaybackStatus();
    });
  }
  
  /// 停止监控
  void stopMonitoring() {
    AppLogger.audio('停止监控音频播放 - 用户ID: $userId', tag: '音频播放监控');
    
    _monitorTimer?.cancel();
    _monitorTimer = null;
    
    _retryTimer?.cancel();
    _retryTimer = null;
    
    _status = AudioPlaybackStatus.stopped;
    _notifyStatusChanged();
  }
  
  /// 检查播放状态
  Future<void> _checkPlaybackStatus() async {
    try {
      final audioTracks = stream.getAudioTracks();
      
      if (audioTracks.isEmpty) {
        AppLogger.warning('⚠️ [音频播放监控] 流中没有音频轨道 - 用户ID: $userId, 流ID: ${stream.id}', tag: '音频播放监控');
        _handlePlaybackFailure();
        return;
      }
      
      // 检查每个音频轨道的状态
      bool hasActiveTrack = false;
      for (var track in audioTracks) {
        // 检查轨道是否启用且未静音
        if (track.enabled && track.muted != true) {
          hasActiveTrack = true;
          
          // 尝试获取音频音量
          await _updateAudioLevel(track);
          
          break;
        }
      }
      
      if (!hasActiveTrack) {
        AppLogger.warning('⚠️ [音频播放监控] 没有活动的音频轨道 - 用户ID: $userId', tag: '音频播放监控');
        _handlePlaybackFailure();
        return;
      }
      
      // 播放正常，重置失败计数
      if (_consecutiveFailures > 0) {
        AppLogger.success('✅ [音频播放监控] 播放已恢复 - 用户ID: $userId, 之前失败次数: $_consecutiveFailures', tag: '音频播放监控');
        _consecutiveFailures = 0;
      }
      
      // 更新状态为播放中
      if (_status != AudioPlaybackStatus.playing) {
        _status = AudioPlaybackStatus.playing;
        _notifyStatusChanged();
        AppLogger.success('✅ [音频播放监控] 音频正在播放 - 用户ID: $userId, 音量: ${_audioLevel.toStringAsFixed(4)}', tag: '音频播放监控');
      }
      
    } catch (e, stackTrace) {
      AppLogger.error('检查播放状态失败', tag: '音频播放监控', error: e, stackTrace: stackTrace);
      _handlePlaybackFailure();
    }
  }
  
  /// 更新音频音量
  Future<void> _updateAudioLevel(MediaStreamTrack track) async {
    try {
      if (peerConnection == null) {
        // 没有 PeerConnection，无法获取统计信息
        return;
      }
      
      // 使用 WebRTC 的 getStats API 获取音频音量
      final stats = await peerConnection!.getStats(track);
      
      // 查找音频输入/输出统计
      for (var report in stats) {
        // 对于远程音频，查找 inbound-rtp 类型
        if (report.type == 'inbound-rtp' || report.type == 'remote-inbound-rtp') {
          // 尝试获取 audioLevel（标准化值，0-1之间）
          if (report.values.containsKey('audioLevel')) {
            final level = report.values['audioLevel'];
            if (level is num) {
              final newLevel = level.toDouble();
              if ((newLevel - _audioLevel).abs() > 0.01) {
                // 音量变化超过 1%，更新并通知
                _audioLevel = newLevel;
                _notifyVolumeChanged();
                AppLogger.audio('🔊 [音频播放监控] 音量更新 - 用户ID: $userId, 音量: ${_audioLevel.toStringAsFixed(4)}', tag: '音频播放监控');
              }
              return;
            }
          }
          
          // 尝试获取 totalAudioEnergy（总音频能量）
          if (report.values.containsKey('totalAudioEnergy')) {
            final energy = report.values['totalAudioEnergy'];
            if (energy is num) {
              // 将能量值归一化到 0-1 范围（这是一个简化的归一化）
              // 实际应用中可能需要根据具体情况调整
              final normalizedLevel = (energy.toDouble() / 1000.0).clamp(0.0, 1.0);
              if ((normalizedLevel - _audioLevel).abs() > 0.01) {
                _audioLevel = normalizedLevel;
                _notifyVolumeChanged();
                AppLogger.audio('🔊 [音频播放监控] 音量更新（从能量值） - 用户ID: $userId, 音量: ${_audioLevel.toStringAsFixed(4)}', tag: '音频播放监控');
              }
              return;
            }
          }
        }
      }
      
      // 如果无法获取统计信息，使用降级方案
      // 基于轨道状态估算（如果轨道启用且未静音，假设有声音）
      if (track.enabled && track.muted != true) {
        // 使用一个较小的值表示可能有声音，但不准确
        const estimatedLevel = 0.1;
        if ((estimatedLevel - _audioLevel).abs() > 0.1) {
          _audioLevel = estimatedLevel;
          _notifyVolumeChanged();
        }
      } else {
        _audioLevel = 0.0;
        _notifyVolumeChanged();
      }
      
    } catch (e) {
      AppLogger.warning('获取音频音量失败 - 用户ID: $userId, 错误: $e', tag: '音频播放监控');
      // 失败时不清除音量，保持上次的值
    }
  }
  
  /// 处理播放失败
  void _handlePlaybackFailure() {
    _consecutiveFailures++;
    
    AppLogger.warning('⚠️ [音频播放监控] 播放检测失败 - 用户ID: $userId, 连续失败次数: $_consecutiveFailures/$_failureThreshold', tag: '音频播放监控');
    
    // 如果连续失败次数达到阈值，认为播放失败
    if (_consecutiveFailures >= _failureThreshold) {
      if (_status != AudioPlaybackStatus.failed) {
        _status = AudioPlaybackStatus.failed;
        _notifyStatusChanged();
        AppLogger.error('❌ [音频播放监控] 播放失败 - 用户ID: $userId, 连续失败次数: $_consecutiveFailures', tag: '音频播放监控');
        
        // 触发重试机制
        _scheduleRetry();
      }
    }
  }
  
  /// 安排重试
  void _scheduleRetry() {
    if (_retryTimer != null && _retryTimer!.isActive) {
      // 已有重试任务在运行
      return;
    }
    
    final retryCount = (_consecutiveFailures / _failureThreshold).floor();
    if (retryCount >= _maxRetries) {
      AppLogger.error('❌ [音频播放监控] 已达到最大重试次数，停止重试 - 用户ID: $userId', tag: '音频播放监控');
      return;
    }
    
    AppLogger.audio('⏳ [音频播放监控] 安排重试 - 用户ID: $userId, 重试次数: ${retryCount + 1}/$_maxRetries, 延迟: ${_retryDelay.inSeconds}秒', tag: '音频播放监控');
    
    _retryTimer = Timer(_retryDelay, () {
      _retryPlayback();
    });
  }
  
  /// 重试播放
  Future<void> _retryPlayback() async {
    AppLogger.audio('🔄 [音频播放监控] 开始重试播放 - 用户ID: $userId', tag: '音频播放监控');
    
    try {
      // 如果有失败回调，先调用它
      if (onPlaybackFailed != null) {
        final shouldRetry = await onPlaybackFailed!();
        if (!shouldRetry) {
          AppLogger.warning('⚠️ [音频播放监控] 重试被取消 - 用户ID: $userId', tag: '音频播放监控');
          return;
        }
      }
      
      // 尝试恢复播放
      final audioTracks = stream.getAudioTracks();
      if (audioTracks.isEmpty) {
        AppLogger.warning('⚠️ [音频播放监控] 重试失败：流中没有音频轨道 - 用户ID: $userId', tag: '音频播放监控');
        _scheduleRetry();
        return;
      }
      
      // 确保所有音频轨道都已启用
      bool hasActiveTrack = false;
      for (var track in audioTracks) {
        if (!track.enabled) {
          track.enabled = true;
          AppLogger.audio('✅ [音频播放监控] 启用音频轨道 - 用户ID: $userId, 轨道ID: ${track.id}', tag: '音频播放监控');
        }
        if (track.enabled && track.muted != true) {
          hasActiveTrack = true;
        }
      }
      
      if (hasActiveTrack) {
        // 重置失败计数
        _consecutiveFailures = 0;
        _status = AudioPlaybackStatus.playing;
        _notifyStatusChanged();
        AppLogger.success('✅ [音频播放监控] 重试成功，播放已恢复 - 用户ID: $userId', tag: '音频播放监控');
      } else {
        AppLogger.warning('⚠️ [音频播放监控] 重试失败：没有活动的音频轨道 - 用户ID: $userId', tag: '音频播放监控');
        _scheduleRetry();
      }
      
    } catch (e, stackTrace) {
      AppLogger.error('重试播放失败', tag: '音频播放监控', error: e, stackTrace: stackTrace);
      _scheduleRetry();
    }
  }
  
  /// 通知状态变化
  void _notifyStatusChanged() {
    if (onStatusChanged != null) {
      onStatusChanged!(_status);
    }
  }
  
  /// 通知音量变化
  void _notifyVolumeChanged() {
    if (onVolumeChanged != null) {
      onVolumeChanged!(_audioLevel);
    }
  }
  
  /// 释放资源
  void dispose() {
    stopMonitoring();
    AppLogger.audio('释放音频播放监控器 - 用户ID: $userId', tag: '音频播放监控');
  }
}

