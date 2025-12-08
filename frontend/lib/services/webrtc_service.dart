import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'signaling_service.dart';
import 'signaling/signaling_messages.dart';
import '../utils/app_logger.dart';
import 'audio_playback_monitor.dart';

/// WebRTC 服务
/// 管理 WebRTC 连接和媒体流
class WebRTCService {
  final SignalingService _signalingService;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  final List<MediaStream> _remoteStreams = [];
  
  // 流与用户ID的映射关系
  // 注意：由于WebRTC的流ID可能不直接包含用户ID，需要通过其他方式建立映射
  // 这里使用流ID作为key，用户ID作为value
  final Map<String, int> _streamToUserIdMap = {};
  
  // 回调函数：用于在收到流时尝试匹配用户ID（由外部设置）
  int? Function(String streamId)? _onStreamReceived;
  
  // 音频播放质量监控器（按用户ID和流ID管理）
  final Map<String, AudioPlaybackMonitor> _playbackMonitors = {};
  
  // 播放状态变化流（用户ID -> 状态）
  final _playbackStatusController = StreamController<Map<int, AudioPlaybackStatus>>.broadcast();
  Stream<Map<int, AudioPlaybackStatus>> get playbackStatusStream => _playbackStatusController.stream;
  
  // 音频音量变化流（用户ID -> 音量）
  final _audioVolumeController = StreamController<Map<int, double>>.broadcast();
  Stream<Map<int, double>> get audioVolumeStream => _audioVolumeController.stream;
  
  // 远程流控制器
  final _remoteStreamController = StreamController<List<MediaStream>>.broadcast();
  Stream<List<MediaStream>> get remoteStreamsStream => _remoteStreamController.stream;
  
  /// 获取当前所有远程流（用于同步访问）
  List<MediaStream> get currentRemoteStreams => List.from(_remoteStreams);

  // 本地流控制器
  final _localStreamController = StreamController<MediaStream?>.broadcast();
  Stream<MediaStream?> get localStreamStream => _localStreamController.stream;
  
  /// 获取当前本地流（用于同步访问）
  MediaStream? get currentLocalStream => _localStream;

  // ICE candidate 缓存：在远程描述设置之前收到的 candidates 会被缓存
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteDescriptionSet = false;

  // 连接状态管理
  final _connectionStateController = StreamController<RTCPeerConnectionState>.broadcast();
  Stream<RTCPeerConnectionState> get connectionStateStream => _connectionStateController.stream;
  
  final _iceConnectionStateController = StreamController<RTCIceConnectionState>.broadcast();
  Stream<RTCIceConnectionState> get iceConnectionStateStream => _iceConnectionStateController.stream;

  // 自动重连相关
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 3);
  bool _shouldAutoReconnect = true;
  bool _isReconnecting = false;
  RTCPeerConnectionState? _lastConnectionState;
  RTCIceConnectionState? _lastIceConnectionState;

  WebRTCService(this._signalingService) {
    _setupSignalingListeners();
  }

  /// 设置信令监听
  void _setupSignalingListeners() {
    debugPrint('_setupSignalingListeners');

    _signalingService.messageStream.listen((message) {
      switch (message.type) {
        case SignalingMessageType.answer:
          _handleAnswer(message);
          break;
        case SignalingMessageType.candidate:
          _handleCandidate(message);
          break;
        case SignalingMessageType.connected:
          debugPrint('WebRTC 连接成功');
          // 连接成功，可以开始创建 offer
          // WebSocket 连接成功
          break;
        default:
          break;
      }
    });
  }

  /// 初始化 WebRTC 连接
  Future<void> initialize({bool forceReinitialize = false}) async {
    debugPrint('WebRTC initialize');

    // 如果已有连接且不需要强制重新初始化，则跳过
    if (_peerConnection != null && !forceReinitialize) {
      AppLogger.webrtc('WebRTC连接已存在，跳过初始化');
      return;
    }
    
    // 如果强制重新初始化，先清理旧连接和流
    if (forceReinitialize || _peerConnection != null) {
      // 先重置状态，避免在处理过程中收到消息
      _remoteDescriptionSet = false;
      _pendingCandidates.clear();
      
      if (_peerConnection != null) {
        try {
          // 先关闭连接
          await _peerConnection!.close();
        } catch (e) {
          AppLogger.error('关闭旧 PeerConnection 时出错', error: e);
        }
        _peerConnection = null;
      }
      
      if (_localStream != null) {
        try {
          await _localStream!.dispose();
        } catch (e) {
          AppLogger.error('释放本地流时出错', error: e);
        }
        _localStream = null;
      }
      
      for (var stream in _remoteStreams) {
        try {
          await stream.dispose();
        } catch (e) {
          AppLogger.error('释放远程流时出错', error: e);
        }
      }
      _remoteStreams.clear();
      
      // 等待一下，确保资源完全释放
      await Future.delayed(const Duration(milliseconds: 100));
    }

    // 重置远程描述状态和清空 candidate 缓存（确保状态正确）
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    
    // 创建 PeerConnection 配置，优化连接质量和性能
    // 注意：对于纯音频连接，使用 'balanced' 策略而不是 'max-bundle'
    // 'max-bundle' 策略期望有多个媒体流（音频+视频），纯音频时可能导致连接问题
    final configuration = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
      // ICE候选策略：优先host，然后srflx，最后relay
      'iceCandidateType': 'all', // 'all', 'relay', 'none'
      // ICE传输策略：优先UDP，然后TCP
      'iceTransportPolicy': 'all', // 'all', 'relay'
      // 带宽配置（可选，单位：bps）
      // 音频通常需要 32-64 kbps
      // 对于纯音频连接，使用 'balanced' 策略（兼容性更好）
      // 如果将来需要支持视频，可以改为 'max-bundle'
      'bundlePolicy': 'balanced', // 捆绑策略：平衡模式（支持纯音频连接）
      'rtcpMuxPolicy': 'require',   // 要求RTCP复用
    };

    _peerConnection = await createPeerConnection(configuration);

    // 监听连接状态变化
    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      _lastConnectionState = state;
      _connectionStateController.add(state);
      AppLogger.webrtc('WebRTC 连接状态变化: $state');
      
      // 处理连接状态变化
      _handleConnectionStateChange(state);
    };

    // 监听 ICE 连接状态变化
    _peerConnection!.onIceConnectionState = (RTCIceConnectionState state) {
      _lastIceConnectionState = state;
      _iceConnectionStateController.add(state);
      AppLogger.webrtc('WebRTC ICE 连接状态变化: $state');
      
      // 处理 ICE 连接状态变化
      _handleIceConnectionStateChange(state);
    };

    // 监听 ICE candidate
    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        _signalingService.sendCandidate(
          candidate.candidate!,
          candidate.sdpMLineIndex ?? 0,
          candidate.sdpMid ?? '',
        );
      }
    };

    // 监听远程流
    _peerConnection!.onTrack = (RTCTrackEvent event) {
      debugPrint('_peerConnection.onTrack 收到轨道 - 轨道ID: ${event.track.id}, 轨道类型: ${event.track.kind}, 流ID: ${event.streams[0].id}');

      if (event.streams.isNotEmpty) {
        final stream = event.streams[0];
        final track = event.track;
        
        // 获取流对应的用户ID
        var userId = _streamToUserIdMap[stream.id];
        
        // 如果用户ID未知，尝试通过回调函数匹配
        if (userId == null && _onStreamReceived != null) {
          userId = _onStreamReceived!(stream.id);
          if (userId != null) {
            _streamToUserIdMap[stream.id] = userId;
            debugPrint('✅ [WebRTC] 通过回调函数匹配流到用户ID - 流ID: ${stream.id}, 用户ID: $userId');
          }
        }
        
        final userIdStr = userId != null ? '用户ID: $userId' : '用户ID: 未知';
        
        // 首先记录收到的所有轨道类型（用于调试）
        AppLogger.audio('[onTrack] 收到远程轨道 - $userIdStr, 轨道类型: ${track.kind}, 流ID: ${stream.id}, 轨道ID: ${track.id}, 轨道标签: ${track.label}', tag: '音频播放');
        
        // 检查流是否已经存在，避免重复添加
        if (!_remoteStreams.contains(stream)) {
          _remoteStreams.add(stream);
          
          // 记录收到的音频/视频流
          final audioTracks = stream.getAudioTracks();
          final videoTracks = stream.getVideoTracks();
          
          AppLogger.audio('[onTrack] 流信息 - $userIdStr, 流ID: ${stream.id}, 音频轨道数: ${audioTracks.length}, 视频轨道数: ${videoTracks.length}', tag: '音频播放');
          
          // 如果流中没有音频轨道，输出警告并检查轨道状态
          if (audioTracks.isEmpty && track.kind == 'audio') {
            AppLogger.warning('⚠️ [onTrack] 收到音频轨道但流中没有音频轨道 - $userIdStr, 流ID: ${stream.id}, 轨道ID: ${track.id}', tag: '音频播放');
            AppLogger.warning('⚠️ [onTrack] 这可能是因为：1) 流中的轨道还没有被添加 2) 这是视频流而不是音频流', tag: '音频播放');
            
            // 检查轨道是否在流中（可能轨道和流是分开的）
            AppLogger.audio('📊 [onTrack] 轨道详细信息 - 轨道ID: ${track.id}, 轨道标签: ${track.label}, 轨道类型: ${track.kind}, 已启用: ${track.enabled}, 静音: ${track.muted}', tag: '音频播放');
            AppLogger.audio('📊 [onTrack] 流详细信息 - 流ID: ${stream.id}, 流标签: ${stream.id}, 轨道数: ${stream.getTracks().length}', tag: '音频播放');
            
            // 列出流中的所有轨道
            final allTracks = stream.getTracks();
            AppLogger.audio('📊 [onTrack] 流中的所有轨道 - 流ID: ${stream.id}, 轨道数量: ${allTracks.length}', tag: '音频播放');
            for (var t in allTracks) {
              AppLogger.audio('📊 [onTrack] 轨道 - 类型: ${t.kind}, ID: ${t.id}, 标签: ${t.label}, 已启用: ${t.enabled}, 静音: ${t.muted}', tag: '音频播放');
            }
            
            // 等待一段时间后再次检查（流可能还在初始化）
            Future.delayed(const Duration(milliseconds: 1000), () {
              final delayedAudioTracks = stream.getAudioTracks();
              if (delayedAudioTracks.isNotEmpty) {
                AppLogger.success('✅ [onTrack] 延迟检查：流中现在有 ${delayedAudioTracks.length} 个音频轨道 - $userIdStr, 流ID: ${stream.id}', tag: '音频播放');
              } else {
                AppLogger.warning('⚠️ [onTrack] 延迟检查：流中仍然没有音频轨道 - $userIdStr, 流ID: ${stream.id}', tag: '音频播放');
                AppLogger.warning('⚠️ [onTrack] 这可能是因为：1) SFU没有转发音频流 2) 流中的音频轨道被移除了', tag: '音频播放');
              }
            });
          }
          
          if (track.kind == 'audio') {
            AppLogger.audio('[onTrack] 收到远程音频流 - $userIdStr, 流ID: ${stream.id}, 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}, 静音: ${track.muted}, 音频轨道数: ${audioTracks.length}', tag: '音频播放');
            
            // 详细检查每个音频轨道
            for (var audioTrack in audioTracks) {
              AppLogger.audio('[onTrack] 音频轨道详情 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
              
              // 确保音频轨道已启用
              if (!audioTrack.enabled) {
                AppLogger.warning('⚠️ [音频播放] 音频轨道未启用，尝试启用 - $userIdStr, 轨道ID: ${audioTrack.id}', tag: '音频播放');
                audioTrack.enabled = true;
              }
              
              // 检查轨道状态
              if (audioTrack.muted == true) {
                AppLogger.warning('⚠️ [音频播放] 音频轨道被静音 - $userIdStr, 轨道ID: ${audioTrack.id}', tag: '音频播放');
              }
              
              // 检查播放条件
              if (audioTrack.enabled && audioTrack.muted != true) {
                AppLogger.success('✅ [音频播放] 音频轨道已就绪，应该正在播放 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}', tag: '音频播放');
              }
            }
            
            // 延迟检查播放状态
            Future.delayed(const Duration(milliseconds: 500), () {
              for (var audioTrack in audioTracks) {
                AppLogger.audio('🔊 [音频播放] 播放状态检查 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
                
                if (audioTrack.enabled && audioTrack.muted != true) {
                  AppLogger.success('✅ [音频播放] 音频应该正在播放中 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}', tag: '音频播放');
                } else {
                  AppLogger.warning('⚠️ [音频播放] 音频可能未播放 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
                }
              }
            });
          } else if (track.kind == 'video') {
            AppLogger.audio('[视频接收] 收到远程视频流 - 流ID: ${stream.id}, 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}, 视频轨道数: ${videoTracks.length}', tag: '音频播放');
          } else {
            AppLogger.audio('[媒体接收] 收到远程媒体流 - 流ID: ${stream.id}, 轨道类型: ${track.kind}, 轨道ID: ${track.id}', tag: '音频播放');
          }
          
          // 检查流中的音频轨道（用于处理音频播放）
          // 注意：在SFU架构中，音频和视频可能在不同的流中，这是正常的
          if (audioTracks.isNotEmpty) {
            AppLogger.audio('[音频接收] 流中包含 ${audioTracks.length} 个音频轨道，开始检查 - $userIdStr, 流ID: ${stream.id}', tag: '音频播放');

            for (var audioTrack in audioTracks) {
              AppLogger.audio('[音频接收] 流中的音频轨道 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
              
              // 确保音频轨道已启用
              if (!audioTrack.enabled) {
                AppLogger.warning('⚠️ [音频播放] 音频轨道未启用，尝试启用 - $userIdStr, 轨道ID: ${audioTrack.id}', tag: '音频播放');
                audioTrack.enabled = true;
              }
              
              // 检查播放条件
              if (audioTrack.enabled && audioTrack.muted != true) {
                AppLogger.success('✅ [音频播放] 音频轨道已就绪，应该正在播放 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}', tag: '音频播放');
              } else {
                AppLogger.warning('⚠️ [音频播放] 音频轨道可能未播放 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
              }
            }
            
            // 延迟检查播放状态
            Future.delayed(const Duration(milliseconds: 1000), () {
              AppLogger.audio('🔊 [音频播放] 延迟检查播放状态 - $userIdStr, 流ID: ${stream.id}', tag: '音频播放');
              for (var audioTrack in audioTracks) {
                AppLogger.audio('🔊 [音频播放] 播放状态检查 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
                
                if (audioTrack.enabled && audioTrack.muted != true) {
                  AppLogger.success('✅ [音频播放] 音频应该正在播放中 - $userIdStr, 轨道ID: ${audioTrack.id}, 标签: ${audioTrack.label}', tag: '音频播放');
                } else {
                  AppLogger.warning('⚠️ [音频播放] 音频可能未播放 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
                }
              }
            });
          } else {
            // 只有在收到音频轨道但流中没有音频轨道时才输出警告
            // 如果收到的是视频轨道，流中没有音频轨道是正常的（视频流可能只包含视频）
            if (track.kind == 'audio') {
              AppLogger.warning('⚠️ [音频播放] 收到音频轨道但流中没有音频轨道 - $userIdStr, 流ID: ${stream.id}, 轨道ID: ${track.id}', tag: '音频播放');
            } else {
              // 视频流中没有音频轨道是正常的，只记录调试信息
              AppLogger.audio('ℹ️ [音频播放] 视频流中没有音频轨道（正常情况） - $userIdStr, 流ID: ${stream.id}, 轨道类型: ${track.kind}', tag: '音频播放');
            }
          }
          
          // 如果收到音频轨道，启动播放质量监控
          if (track.kind == 'audio' && userId != null) {
            _startPlaybackMonitoring(stream, userId);
          }
          
          // 延迟通知，避免频繁触发
          Future.delayed(const Duration(milliseconds: 100), () {
            _remoteStreamController.add(List.from(_remoteStreams));
            AppLogger.audio('[音频接收] 远程流已添加到列表 - $userIdStr, 流ID: ${stream.id}, 当前远程流总数: ${_remoteStreams.length}', tag: '音频播放');
          });
        } else {
          AppLogger.audio('[音频接收] 远程流已存在，跳过添加 - $userIdStr, 流ID: ${stream.id}', tag: '音频播放');
          
          // 即使流已存在，也检查音频轨道状态
          if (track.kind == 'audio') {
            final audioTracks = stream.getAudioTracks();
            for (var audioTrack in audioTracks) {
              AppLogger.audio('[音频接收] 已存在流的音频轨道状态 - $userIdStr, 轨道ID: ${audioTrack.id}, 已启用: ${audioTrack.enabled}, 静音: ${audioTrack.muted}', tag: '音频播放');
            }
          }
        }
      }
    };

    // 获取本地媒体流（只获取音频，不获取视频）
    await _getUserMedia();
  }

  /// 获取用户媒体（只获取音频，不获取视频）
  Future<void> _getUserMedia() async {
    debugPrint('_getUserMedia');

    try {
      // 先尝试使用简化的音频约束（Mac 上兼容性更好）
      // 如果失败，再尝试详细的约束
      Map<String, dynamic> constraints;
      
      // 在 Mac 上，先使用简单的约束
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        constraints = <String, dynamic>{
          'audio': true, // 使用简单的音频约束
          'video': false,
        };
        AppLogger.audio('Mac 平台 - 使用简化音频约束', tag: '音频传输');
      } else {
        // 其他平台使用详细约束
        constraints = <String, dynamic>{
          'audio': {
            'echoCancellation': true,
            'noiseSuppression': true,
            'autoGainControl': true,
          },
          'video': false,
        };
        AppLogger.audio('其他平台 - 使用详细音频约束', tag: '音频传输');
      }

      AppLogger.audio('开始获取本地媒体流 - 平台: $defaultTargetPlatform, 音频约束: ${constraints['audio']}', tag: '音频传输');
      
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);

      if (_localStream == null) {
        AppLogger.error('获取本地媒体流失败 - 流为null', tag: '音频传输');
        throw Exception('无法获取音频流：设备可能不可用或权限被拒绝');
      }
      
      AppLogger.success('成功获取本地媒体流 - 流ID: ${_localStream!.id}', tag: '音频传输');

      // 检查音频轨道
      final audioTracks = _localStream!.getAudioTracks();
      final videoTracks = _localStream!.getVideoTracks();
      
      AppLogger.audio('流信息 - 流ID: ${_localStream!.id}, 音频轨道数: ${audioTracks.length}, 视频轨道数: ${videoTracks.length}', tag: '音频传输');
      
      if (audioTracks.isEmpty) {
        AppLogger.error('警告：音频流中没有音频轨道！', tag: '音频传输');
        throw Exception('获取的音频流中没有音频轨道，可能是权限问题或设备问题');
      }
      
      // 检查每个音频轨道的状态
      for (var track in audioTracks) {
        AppLogger.audio('音频轨道详情 - 轨道ID: ${track.id}, 标签: ${track.label}, 已启用: ${track.enabled}, 静音: ${track.muted}', tag: '音频传输');
        
        if (!track.enabled) {
          AppLogger.warning('警告：音频轨道未启用！', tag: '音频传输');
        }
        if (track.muted == true) {
          AppLogger.warning('警告：音频轨道被静音！', tag: '音频传输');
        }
      }
      
      // 将本地流添加到 PeerConnection
      _localStream!.getTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
        if (track.kind == 'audio') {
          AppLogger.audio('添加音频轨道到PeerConnection - 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}, 静音: ${track.muted}', tag: '音频传输');
        }
      });

      // 延迟通知，避免频繁触发
      Future.delayed(const Duration(milliseconds: 100), () {
        _localStreamController.add(_localStream);
        AppLogger.audio('本地音频流已准备就绪 - 流ID: ${_localStream!.id}, 音频轨道数: ${audioTracks.length}', tag: '音频传输');
      });
    } catch (e, stackTrace) {
      // 详细错误处理和日志
      AppLogger.error('获取媒体流异常', tag: '音频传输', error: e, stackTrace: stackTrace);
      
      String errorMessage = '无法访问麦克风';
      
      final errorString = e.toString();
      if (errorString.contains('NotFoundError') || errorString.contains('NotFound')) {
        errorMessage = '未找到麦克风设备。\n\n请检查：\n1. 麦克风设备是否已连接\n2. 系统设置 > 隐私与安全性 > 麦克风 中是否已授权此应用\n3. 应用是否在系统设置中被允许使用麦克风';
      } else if (errorString.contains('NotAllowedError') || errorString.contains('Permission') || errorString.contains('denied')) {
        errorMessage = '麦克风权限被拒绝。\n\n请按以下步骤操作：\n1. 打开"系统设置"\n2. 进入"隐私与安全性"\n3. 选择"麦克风"\n4. 找到并启用此应用的麦克风权限\n5. 重新启动应用';
      } else if (errorString.contains('NotReadableError') || errorString.contains('NotReadable')) {
        errorMessage = '麦克风设备被其他应用占用。\n\n请关闭其他使用麦克风的应用后重试';
      } else if (errorString.contains('OverconstrainedError')) {
        errorMessage = '音频约束无法满足。\n\n请检查麦克风设备是否支持所需的音频格式';
      } else if (errorString.contains('没有音频轨道')) {
        errorMessage = '获取的音频流中没有音频轨道。\n\n这可能是权限问题，请检查系统设置中的麦克风权限';
      }
      
      AppLogger.error('最终错误消息: $errorMessage', tag: '音频传输');
      throw Exception('$errorMessage\n\n错误详情: $e');
    }
    
    /* 原始实现已注释
    try {
      // flutter_webrtc 在所有平台都使用 navigator.mediaDevices.getUserMedia
      // 但需要确保权限已授予
      final constraints = <String, dynamic>{
        'audio': true,
        'video': true, // 简化配置，让系统自动选择摄像头
      };

      _localStream = await navigator.mediaDevices.getUserMedia(constraints);

      if (_localStream == null) {
        throw Exception('无法获取媒体流：设备可能不可用或权限被拒绝');
      }

      // 将本地流添加到 PeerConnection
      _localStream!.getTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
      });

      _localStreamController.add(_localStream);
    } catch (e) {
      // 详细错误处理
      String errorMessage = '无法访问摄像头或麦克风';
      
      if (e.toString().contains('NotFoundError') || e.toString().contains('NotFound')) {
        errorMessage = '未找到摄像头或麦克风设备。\n请检查：\n1. 设备是否已连接\n2. 系统设置 > 隐私与安全性 > 摄像头/麦克风 中是否已授权';
      } else if (e.toString().contains('NotAllowedError') || e.toString().contains('Permission')) {
        errorMessage = '权限被拒绝。\n请在系统设置 > 隐私与安全性 > 摄像头/麦克风 中授权此应用';
      } else if (e.toString().contains('NotReadableError')) {
        errorMessage = '设备被其他应用占用。\n请关闭其他使用摄像头/麦克风的应用后重试';
      }
      
      throw Exception('$errorMessage\n\n错误详情: $e');
    }
    */
  }

  /// 创建并发送 offer
  Future<void> createOffer() async {
    if (_peerConnection == null) {
      await initialize();
    }

    // 检查连接状态
    if (_peerConnection == null) {
      throw Exception('PeerConnection 初始化失败');
    }

    // 如果远程描述已设置，说明已经完成了一次连接，需要重新初始化
    if (_remoteDescriptionSet) {
      AppLogger.webrtc('检测到已存在的连接，重新初始化以创建新的 offer');
      await initialize(forceReinitialize: true);
    }

    // 检查本地流和音频轨道状态
    if (_localStream == null) {
      AppLogger.warning('本地流不存在，尝试重新获取', tag: '音频传输');
      await _getUserMedia();
    }

    // 验证音频轨道是否已添加到 PeerConnection
    if (_localStream != null) {
      final audioTracks = _localStream!.getAudioTracks();
      AppLogger.audio('创建 offer 前检查 - 本地流ID: ${_localStream!.id}, 音频轨道数: ${audioTracks.length}', tag: '音频传输');
      
      if (audioTracks.isEmpty) {
        AppLogger.error('警告：本地流中没有音频轨道，无法创建包含音频的 offer', tag: '音频传输');
      } else {
        for (var track in audioTracks) {
          AppLogger.audio('音频轨道状态 - 轨道ID: ${track.id}, 已启用: ${track.enabled}, 静音: ${track.muted}', tag: '音频传输');
          
          // 确保轨道已添加到 PeerConnection
          // 检查 PeerConnection 中是否已有此轨道
          try {
            final senders = await _peerConnection!.getSenders();
            bool trackAdded = false;
            for (var sender in senders) {
              if (sender.track?.id == track.id) {
                trackAdded = true;
                AppLogger.audio('✓ 音频轨道已添加到 PeerConnection - 轨道ID: ${track.id}', tag: '音频传输');
                break;
              }
            }
            
            if (!trackAdded) {
              AppLogger.warning('音频轨道未添加到 PeerConnection，现在添加 - 轨道ID: ${track.id}', tag: '音频传输');
              await _peerConnection!.addTrack(track, _localStream!);
              AppLogger.success('✓ 音频轨道已添加到 PeerConnection - 轨道ID: ${track.id}', tag: '音频传输');
            }
          } catch (e) {
            AppLogger.error('检查/添加音频轨道到 PeerConnection 时出错', tag: '音频传输', error: e);
          }
        }
      }
    } else {
      AppLogger.error('无法创建 offer：本地流为 null', tag: '音频传输');
      throw Exception('本地流未初始化，无法创建 offer');
    }

    try {
      final offer = await _peerConnection!.createOffer();
      
      // 检查 SDP 中是否包含音频媒体部分
      final sdp = offer.sdp ?? '';
      final hasAudio = sdp.contains('m=audio');
      final hasVideo = sdp.contains('m=video');
      
      AppLogger.audio('创建 offer 完成 - 包含音频: $hasAudio, 包含视频: $hasVideo, SDP 长度: ${sdp.length}', tag: '音频传输');
      
      if (!hasAudio) {
        AppLogger.error('⚠️ 警告：创建的 offer 中没有音频媒体部分！', tag: '音频传输');
        // 打印 SDP 内容用于调试
        AppLogger.debug('========== Offer SDP 内容 ==========', tag: '音频传输');
        final lineEnding = sdp.contains('\r\n') ? '\r\n' : '\n';
        final sdpLines = sdp.split(lineEnding);
        for (var i = 0; i < sdpLines.length; i++) {
          AppLogger.debug('${(i + 1).toString().padLeft(4)}: ${sdpLines[i]}', tag: '音频传输');
        }
        AppLogger.debug('====================================', tag: '音频传输');
      } else {
        // 打印音频相关的 SDP 行
        AppLogger.debug('========== Offer SDP 音频部分 ==========', tag: '音频传输');
        final lineEnding = sdp.contains('\r\n') ? '\r\n' : '\n';
        final sdpLines = sdp.split(lineEnding);
        bool inAudioSection = false;
        for (var i = 0; i < sdpLines.length; i++) {
          final line = sdpLines[i];
          if (line.startsWith('m=audio')) {
            inAudioSection = true;
          } else if (line.startsWith('m=')) {
            inAudioSection = false;
          }
          if (inAudioSection || line.startsWith('m=audio')) {
            AppLogger.debug('${(i + 1).toString().padLeft(4)}: ${sdpLines[i]}', tag: '音频传输');
          }
        }
        AppLogger.debug('========================================', tag: '音频传输');
      }
      
      await _peerConnection!.setLocalDescription(offer);

      _signalingService.sendOffer(sdp, offer.type ?? 'offer');
    } catch (e) {
      AppLogger.error('创建 offer 失败', error: e);
      rethrow;
    }
  }

  /// 清理 SDP 中重复的 mid 值
  String _cleanDuplicateMids(String sdp) {
    final lineEnding = sdp.contains('\r\n') ? '\r\n' : '\n';
    final lines = sdp.split(lineEnding);
    
    final seenMids = <String>{};
    final cleanedLines = <String>[];
    int mediaSectionCount = 0;
    
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      
      // 检测媒体行（m=audio 或 m=video）
      if (line.startsWith('m=')) {
        mediaSectionCount++;
        cleanedLines.add(line);
        continue;
      }
      
      // 检查是否是 mid 行
      if (line.startsWith('a=mid:')) {
        // 提取 mid 值（a=mid:0 或 a=mid:1 等）
        // 支持格式：a=mid:0、a=mid:1、a=mid:audio 等
        final midValue = line.substring(6).trim();
        
        // 如果这个 mid 已经见过，跳过（但保留第一个）
        if (seenMids.contains(midValue)) {
          AppLogger.warning('发现重复的 mid: $midValue，跳过此行（第 ${i + 1} 行）', tag: 'WebRTC');
          // 跳过这个重复的 mid 行
          continue;
        }
        
        // 记录这个 mid 值
        seenMids.add(midValue);
        cleanedLines.add(line);
        continue;
      }
      
      // 其他行正常添加
      cleanedLines.add(line);
    }
    
    AppLogger.webrtc('SDP 清理结果 - 原始行数: ${lines.length}, 清理后行数: ${cleanedLines.length}, 媒体部分数: $mediaSectionCount, 唯一 mid 数: ${seenMids.length}');
    
    return cleanedLines.join(lineEnding);
  }

  /// 处理 answer
  Future<void> _handleAnswer(SignalingMessage message) async {
    debugPrint('_handleAnswer, 消息: $message');

    if (_peerConnection == null) {
      AppLogger.error('PeerConnection 不存在，忽略 answer', tag: 'WebRTC');
      return;
    }

    // 检查远程描述是否已经设置，避免重复设置
    if (_remoteDescriptionSet) {
      AppLogger.warning('远程描述已设置，忽略重复的 answer', tag: 'WebRTC');
      return;
    }

    final sdp = message.data['sdp'] as String;
    final type = message.data['type'] as String;

    if (sdp.isEmpty) {
      AppLogger.error('收到空的 SDP，忽略 answer', tag: 'WebRTC');
      return;
    }

    // 记录 SDP 信息（用于调试）
    AppLogger.response('收到 answer - SDP 长度: ${sdp.length}, 类型: $type', tag: 'WebRTC');
    
    // 打印完整 SDP 内容
    AppLogger.debug('========== 完整 SDP 内容 ==========', tag: 'WebRTC');
    final lineEnding = sdp.contains('\r\n') ? '\r\n' : '\n';
    final sdpLines = sdp.split(lineEnding);
    for (var i = 0; i < sdpLines.length; i++) {
      AppLogger.debug('${(i + 1).toString().padLeft(4)}: ${sdpLines[i]}', tag: 'WebRTC');
    }
    AppLogger.debug('====================================', tag: 'WebRTC');
    
    // 详细检查所有 mid 值
    final mids = <String>[];
    final midPositions = <String, List<int>>{}; // mid 值 -> 行号列表
    
    // 找到所有 mid 及其位置
    for (var i = 0; i < sdpLines.length; i++) {
      final line = sdpLines[i];
      if (line.startsWith('a=mid:')) {
        final midValue = line.substring(6).trim();
        mids.add(midValue);
        if (!midPositions.containsKey(midValue)) {
          midPositions[midValue] = [];
        }
        midPositions[midValue]!.add(i + 1); // 行号从 1 开始
      }
    }
    
    final uniqueMids = mids.toSet();
    
    AppLogger.debug('========== MID 检查结果 ==========', tag: 'WebRTC');
    AppLogger.debug('检测到的所有 mid 值: $mids', tag: 'WebRTC');
    AppLogger.debug('唯一的 mid 值: ${uniqueMids.toList()}', tag: 'WebRTC');
    AppLogger.debug('总 mid 数量: ${mids.length}, 唯一 mid 数量: ${uniqueMids.length}', tag: 'WebRTC');
    
    // 检查每个 mid 的位置
    midPositions.forEach((mid, positions) {
      if (positions.length > 1) {
        AppLogger.warning('⚠️ 发现重复的 mid "$mid" 出现在以下行: $positions', tag: 'WebRTC');
      } else {
        AppLogger.debug('✓ mid "$mid" 出现在第 ${positions.first} 行（唯一）', tag: 'WebRTC');
      }
    });
    
    // 检查媒体部分数量
    final mediaSections = sdpLines.where((line) => line.startsWith('m=')).length;
    AppLogger.debug('媒体部分数量: $mediaSections', tag: 'WebRTC');
    AppLogger.debug('====================================', tag: 'WebRTC');
    
    // 始终清理 SDP，确保格式正确（即使没有检测到重复）
    // 这样可以处理各种边界情况，确保 SDP 格式符合 WebRTC 规范
    String cleanedSdp = sdp;
    if (mids.length != uniqueMids.length) {
      AppLogger.warning('检测到重复的 mid 值，尝试清理 SDP', tag: 'WebRTC');
    }
    cleanedSdp = _cleanDuplicateMids(sdp);
    if (cleanedSdp != sdp) {
      AppLogger.success('SDP 清理完成 - 原始长度: ${sdp.length}, 清理后长度: ${cleanedSdp.length}', tag: 'WebRTC');
    }

    try {
      await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(cleanedSdp, type),
      );
      _remoteDescriptionSet = true;
      AppLogger.success('远程描述已设置成功，处理 ${_pendingCandidates.length} 个缓存的 candidates', tag: 'WebRTC');
      
      // 处理所有缓存的 candidates
      for (var candidate in _pendingCandidates) {
        try {
          await _peerConnection!.addCandidate(candidate);
          AppLogger.success('添加缓存的 candidate 成功: ${candidate.candidate}', tag: 'WebRTC');
        } catch (e) {
          AppLogger.error('添加缓存的 candidate 失败', tag: 'WebRTC', error: e);
        }
      }
      _pendingCandidates.clear();
      AppLogger.success('WebRTC 连接建立完成', tag: 'WebRTC');
      
      // 连接建立成功，重置重连计数
      _reconnectAttempts = 0;
      _isReconnecting = false;
    } catch (e, stackTrace) {
      AppLogger.error('设置远程描述失败', tag: 'WebRTC', error: e, stackTrace: stackTrace);
      
      // 打印清理后的 SDP（如果与原始不同）
      if (cleanedSdp != sdp) {
        AppLogger.debug('========== 清理后的 SDP 内容 ==========', tag: 'WebRTC');
        final cleanedLines = cleanedSdp.split(lineEnding);
        for (var i = 0; i < cleanedLines.length; i++) {
          AppLogger.debug('${(i + 1).toString().padLeft(4)}: ${cleanedLines[i]}', tag: 'WebRTC');
        }
        AppLogger.debug('========================================', tag: 'WebRTC');
      }
      
      // 如果设置失败，重置状态，允许下次重试
      _remoteDescriptionSet = false;
      
      // 如果是 SDP 格式错误，尝试清理并重新初始化
      if (e.toString().contains('Duplicate') || e.toString().contains('mid')) {
        AppLogger.warning('检测到 SDP 格式错误，尝试重新初始化连接', tag: 'WebRTC');
        try {
          await initialize(forceReinitialize: true);
          AppLogger.success('连接已重新初始化，可以重新创建 offer', tag: 'WebRTC');
        } catch (reinitError) {
          AppLogger.error('重新初始化失败', tag: 'WebRTC', error: reinitError);
        }
      }
    }
  }

  /// 处理 ICE candidate
  Future<void> _handleCandidate(SignalingMessage message) async {
    debugPrint('_handleCandidate, 消息: $message');

    if (_peerConnection == null) return;

    final candidate = message.data['candidate'] as String;
    final sdpMLineIndex = message.data['sdpMLineIndex'] as int? ?? 0;
    final sdpMid = message.data['sdpMid'] as String? ?? '';

    final rtcCandidate = RTCIceCandidate(candidate, sdpMid, sdpMLineIndex);

    // 检查远程描述是否已设置
    // 如果未设置，将 candidate 缓存起来，等远程描述设置后再处理
    if (!_remoteDescriptionSet) {
      AppLogger.webrtc('远程描述尚未设置，缓存 candidate: $candidate');
      _pendingCandidates.add(rtcCandidate);
      return;
    }

    // 远程描述已设置，可以直接添加 candidate
    try {
      await _peerConnection!.addCandidate(rtcCandidate);
    } catch (e) {
      AppLogger.error('添加 candidate 失败', error: e);
      // 如果添加失败，尝试缓存（可能是其他原因导致远程描述状态不一致）
      if (!_pendingCandidates.contains(rtcCandidate)) {
        _pendingCandidates.add(rtcCandidate);
        AppLogger.warning('添加 candidate 失败，已缓存: $candidate');
      }
    }
  }

  /// 切换静音
  Future<void> toggleMute() async {
    debugPrint('toggleMute');

    if (_peerConnection == null) {
      debugPrint('⚠️ [toggleMute] 切换静音失败 - PeerConnection 不存在');
      return;
    }

    if (_localStream == null) {
      debugPrint('⚠️ [toggleMute] 切换静音失败 - 本地流不存在');
      return;
    }

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      final audioTrack = audioTracks.first;
      final currentEnabled = audioTrack.enabled;
      final newEnabled = !currentEnabled;
      
      // 先更新轨道状态
      audioTrack.enabled = newEnabled;
      debugPrint('[toggleMute] 切换麦克风状态 - 轨道ID: ${audioTrack.id}, 从 ${currentEnabled ? "开启" : "静音"} 切换到 ${newEnabled ? "开启" : "静音"}');
      
      // 立即发送信令消息（同步发送，确保实时性）
      // 麦克风开启时（newEnabled = true），isMuted 应该是 false（未静音）
      // 麦克风关闭时（newEnabled = false），isMuted 应该是 true（静音）
      // 所以发送 !newEnabled，即切换后的静音状态
      _signalingService.sendMuteStatus(!newEnabled);
    } else {
      debugPrint('⚠️ [toggleMute] 切换静音失败 - 没有音频轨道');
    }
  }

  /// 强制静音（被主持人禁言时调用）
  Future<void> forceMute() async {
    if (_localStream == null) {
      debugPrint('⚠️ [音频传输] 强制静音失败 - 本地流不存在');
      return;
    }

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      final audioTrack = audioTracks.first;
      if (audioTrack.enabled) {
        audioTrack.enabled = false;
        debugPrint('🔇 [音频传输] 强制静音 - 轨道ID: ${audioTrack.id}, 原因: 被主持人禁言');
        // 不发送信令消息，因为这是被主持人强制禁言的
      } else {
        debugPrint('🔇 [音频传输] 已处于静音状态 - 轨道ID: ${audioTrack.id}');
      }
    } else {
      debugPrint('⚠️ [音频传输] 强制静音失败 - 没有音频轨道');
    }
  }

  /// 切换视频
  Future<void> toggleVideo() async {
    if (_localStream == null) return;

    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isNotEmpty) {
      final videoTrack = videoTracks.first;
      final currentEnabled = videoTrack.enabled;
      videoTrack.enabled = !currentEnabled;
      _signalingService.sendVideoStatus(!currentEnabled);
    }
  }

  /// 切换摄像头（前后摄像头）
  Future<void> switchCamera() async {
    if (_localStream == null) return;

    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isNotEmpty) {
      final videoTrack = videoTracks.first;
      await Helper.switchCamera(videoTrack);
    }
  }

  /// 是否静音
  bool get isMuted {
    if (_localStream == null) return false;
    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isEmpty) return false;
    return audioTracks.first.enabled == false;
  }

  /// 视频是否开启
  bool get isVideoOn {
    if (_localStream == null) return false;
    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) return false;
    return videoTracks.first.enabled == true;
  }

  /// 获取 RTCPeerConnection（用于语音检测）
  RTCPeerConnection? get peerConnection => _peerConnection;

  /// 设置流与用户ID的映射关系
  /// [streamId] 流的ID
  /// [userId] 用户ID
  void setStreamUserId(String streamId, int userId) {
    _streamToUserIdMap[streamId] = userId;
    debugPrint('设置流与用户ID映射 - 流ID: $streamId, 用户ID: $userId');
  }

  /// 获取流对应的用户ID
  /// [stream] 媒体流
  /// 返回用户ID，如果未找到则返回null
  int? getUserIdForStream(MediaStream stream) {
    return _streamToUserIdMap[stream.id];
  }

  /// 移除流与用户ID的映射关系
  /// [streamId] 流的ID
  void removeStreamUserId(String streamId) {
    _streamToUserIdMap.remove(streamId);
    debugPrint('移除流与用户ID映射 - 流ID: $streamId');
  }
  
  /// 设置流接收回调函数
  /// 当收到远程流但用户ID未知时，会调用此回调尝试匹配用户ID
  /// [callback] 回调函数，接收流ID，返回用户ID（如果匹配成功）
  void setOnStreamReceived(int? Function(String streamId) callback) {
    _onStreamReceived = callback;
  }

  /// 处理连接状态变化
  void _handleConnectionStateChange(RTCPeerConnectionState state) {
    switch (state) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        // 连接成功，重置重连计数
        _reconnectAttempts = 0;
        _isReconnecting = false;
        _cancelReconnectTimer();
        AppLogger.success('WebRTC 连接已建立', tag: 'WebRTC');
        break;
        
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        // 连接断开，尝试重连
        AppLogger.warning('WebRTC 连接已断开', tag: 'WebRTC');
        _scheduleReconnect();
        break;
        
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        // 连接失败，尝试重连
        AppLogger.error('WebRTC 连接失败', tag: 'WebRTC');
        _scheduleReconnect();
        break;
        
      case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        // 连接已关闭，不重连（可能是主动关闭）
        _cancelReconnectTimer();
        _isReconnecting = false;
        AppLogger.webrtc('WebRTC 连接已关闭', tag: 'WebRTC');
        break;
        
      default:
        break;
    }
  }

  /// 处理 ICE 连接状态变化
  void _handleIceConnectionStateChange(RTCIceConnectionState state) {
    switch (state) {
      case RTCIceConnectionState.RTCIceConnectionStateConnected:
      case RTCIceConnectionState.RTCIceConnectionStateCompleted:
        // ICE 连接成功
        AppLogger.success('WebRTC ICE 连接已建立', tag: 'WebRTC');
        break;
        
      case RTCIceConnectionState.RTCIceConnectionStateDisconnected:
        // ICE 连接断开
        AppLogger.warning('WebRTC ICE 连接已断开', tag: 'WebRTC');
        // 如果 PeerConnection 状态也是断开，会触发重连
        break;
        
      case RTCIceConnectionState.RTCIceConnectionStateFailed:
        // ICE 连接失败
        AppLogger.error('WebRTC ICE 连接失败', tag: 'WebRTC');
        // 如果 PeerConnection 状态也是失败，会触发重连
        break;
        
      default:
        break;
    }
  }

  /// 安排自动重连
  void _scheduleReconnect() {
    // 如果不需要自动重连，或正在重连，或已达到最大重连次数，则跳过
    if (!_shouldAutoReconnect || _isReconnecting) {
      return;
    }

    if (_reconnectAttempts >= _maxReconnectAttempts) {
      AppLogger.error('WebRTC 重连次数已达上限（$_maxReconnectAttempts 次），停止重连', tag: 'WebRTC');
      _isReconnecting = false;
      return;
    }

    // 检查 WebSocket 是否已连接（重连需要信令服务器）
    if (!_signalingService.isConnected) {
      AppLogger.warning('WebSocket 未连接，等待 WebSocket 连接后再重连 WebRTC', tag: 'WebRTC');
      // 不立即重连，等待 WebSocket 连接
      return;
    }

    _reconnectAttempts++;
    _isReconnecting = true;
    
    // 指数退避：延迟时间 = 基础延迟 * 重连次数
    final delay = _reconnectDelay * _reconnectAttempts;
    
    AppLogger.webrtc('WebRTC 将在 ${delay.inSeconds} 秒后尝试第 $_reconnectAttempts 次重连', tag: 'WebRTC');
    
    _cancelReconnectTimer();
    _reconnectTimer = Timer(delay, () {
      if (_isReconnecting && _signalingService.isConnected) {
        _reconnect();
      } else {
        _isReconnecting = false;
      }
    });
  }

  /// 执行重连
  Future<void> _reconnect() async {
    if (!_isReconnecting) {
      return;
    }

    try {
      AppLogger.webrtc('开始重连 WebRTC 连接...', tag: 'WebRTC');
      
      // 重新初始化连接（强制重新初始化）
      await initialize(forceReinitialize: true);
      
      // 等待媒体流获取完成
      await Future.delayed(const Duration(milliseconds: 500));
      
      // 重新创建并发送 offer
      await createOffer();
      
      AppLogger.success('WebRTC 重连成功', tag: 'WebRTC');
      _reconnectAttempts = 0;
      _isReconnecting = false;
    } catch (e) {
      AppLogger.error('WebRTC 重连失败', tag: 'WebRTC', error: e);
      
      // 重连失败，继续尝试（如果未达到最大次数）
      if (_reconnectAttempts < _maxReconnectAttempts) {
        _isReconnecting = false; // 重置状态，允许下次重连
        _scheduleReconnect();
      } else {
        _isReconnecting = false;
        AppLogger.error('WebRTC 重连失败，已达到最大重连次数', tag: 'WebRTC');
      }
    }
  }

  /// 取消重连定时器
  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// 启用/禁用自动重连
  void setAutoReconnect(bool enabled) {
    _shouldAutoReconnect = enabled;
    if (!enabled) {
      _cancelReconnectTimer();
      _isReconnecting = false;
    }
  }

  /// 手动触发重连（用于外部调用）
  Future<void> reconnect() async {
    _reconnectAttempts = 0; // 重置计数
    _isReconnecting = false; // 重置状态
    await _reconnect();
  }

  /// 获取当前连接状态
  RTCPeerConnectionState? get connectionState => _lastConnectionState;
  
  /// 获取当前 ICE 连接状态
  RTCIceConnectionState? get iceConnectionState => _lastIceConnectionState;
  
  /// 是否正在重连
  bool get isReconnecting => _isReconnecting;

  /// 清理资源
  Future<void> dispose() async {
    // 停止自动重连
    _shouldAutoReconnect = false;
    _cancelReconnectTimer();
    _isReconnecting = false;

    await _localStream?.dispose();
    _localStream = null;

    // 停止所有播放监控并清理流
    for (var stream in _remoteStreams) {
      final userId = _streamToUserIdMap[stream.id];
      if (userId != null) {
        _stopPlaybackMonitoring(stream, userId);
      }
      await stream.dispose();
    }
    _remoteStreams.clear();

    await _peerConnection?.close();
    _peerConnection = null;

    // 清理缓存的 candidates
    _pendingCandidates.clear();
    _remoteDescriptionSet = false;

    // 清理流与用户ID的映射
    _streamToUserIdMap.clear();

    // 清理所有播放监控器
    for (var monitor in _playbackMonitors.values) {
      monitor.dispose();
    }
    _playbackMonitors.clear();

    // 关闭所有流控制器
    await _remoteStreamController.close();
    await _localStreamController.close();
    await _connectionStateController.close();
    await _iceConnectionStateController.close();
    await _playbackStatusController.close();
    await _audioVolumeController.close();
  }
  
  /// 启动音频播放质量监控
  void _startPlaybackMonitoring(MediaStream stream, int userId) {
    final monitorKey = '${stream.id}_$userId';
    
    // 如果监控器已存在，先停止并清理
    final existingMonitor = _playbackMonitors[monitorKey];
    if (existingMonitor != null) {
      AppLogger.audio('停止现有监控器 - 用户ID: $userId, 流ID: ${stream.id}', tag: '音频播放监控');
      existingMonitor.stopMonitoring();
      _playbackMonitors.remove(monitorKey);
    }
    
    // 创建新的监控器
    final monitor = AudioPlaybackMonitor(
      stream: stream,
      userId: userId,
      peerConnection: _peerConnection,
      onStatusChanged: (status) {
        _notifyPlaybackStatusChanged(userId, status);
      },
      onVolumeChanged: (level) {
        _notifyAudioVolumeChanged(userId, level);
      },
      onPlaybackFailed: () async {
        // 播放失败时的重试逻辑
        AppLogger.warning('⚠️ [音频播放监控] 播放失败，尝试恢复 - 用户ID: $userId', tag: '音频播放监控');
        
        // 尝试重新启用音频轨道
        final audioTracks = stream.getAudioTracks();
        for (var track in audioTracks) {
          if (!track.enabled) {
            track.enabled = true;
            AppLogger.audio('✅ [音频播放监控] 重新启用音频轨道 - 用户ID: $userId, 轨道ID: ${track.id}', tag: '音频播放监控');
          }
        }
        
        // 返回 true 表示应该继续重试
        return true;
      },
    );
    
    // 启动监控
    monitor.startMonitoring();
    _playbackMonitors[monitorKey] = monitor;
    
    AppLogger.success('✅ [音频播放监控] 已启动监控 - 用户ID: $userId, 流ID: ${stream.id}', tag: '音频播放监控');
  }
  
  /// 停止音频播放质量监控
  void _stopPlaybackMonitoring(MediaStream stream, int userId) {
    final monitorKey = '${stream.id}_$userId';
    final monitor = _playbackMonitors[monitorKey];
    
    if (monitor != null) {
      monitor.stopMonitoring();
      monitor.dispose();
      _playbackMonitors.remove(monitorKey);
      AppLogger.audio('✅ [音频播放监控] 已停止监控 - 用户ID: $userId, 流ID: ${stream.id}', tag: '音频播放监控');
    }
  }
  
  /// 通知播放状态变化
  void _notifyPlaybackStatusChanged(int userId, AudioPlaybackStatus status) {
    final statusMap = <int, AudioPlaybackStatus>{};
    for (var entry in _playbackMonitors.entries) {
      final monitorUserId = entry.value.userId;
      statusMap[monitorUserId] = entry.value.status;
    }
    statusMap[userId] = status;
    _playbackStatusController.add(statusMap);
  }
  
  /// 通知音频音量变化
  void _notifyAudioVolumeChanged(int userId, double level) {
    final volumeMap = <int, double>{};
    for (var entry in _playbackMonitors.entries) {
      final monitorUserId = entry.value.userId;
      volumeMap[monitorUserId] = entry.value.audioLevel;
    }
    volumeMap[userId] = level;
    _audioVolumeController.add(volumeMap);
  }
  
  /// 获取指定用户的播放状态
  AudioPlaybackStatus? getPlaybackStatus(int userId) {
    for (var monitor in _playbackMonitors.values) {
      if (monitor.userId == userId) {
        return monitor.status;
      }
    }
    return null;
  }
  
  /// 获取指定用户的音频音量
  double getAudioVolume(int userId) {
    for (var monitor in _playbackMonitors.values) {
      if (monitor.userId == userId) {
        return monitor.audioLevel;
      }
    }
    return 0.0;
  }
}

