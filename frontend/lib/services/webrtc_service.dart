import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'signaling_service.dart';
import 'signaling/signaling_messages.dart';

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
  
  // 远程流控制器
  final _remoteStreamController = StreamController<List<MediaStream>>.broadcast();
  Stream<List<MediaStream>> get remoteStreamsStream => _remoteStreamController.stream;
  
  /// 获取当前所有远程流（用于同步访问）
  List<MediaStream> get currentRemoteStreams => List.from(_remoteStreams);

  // 本地流控制器
  final _localStreamController = StreamController<MediaStream?>.broadcast();
  Stream<MediaStream?> get localStreamStream => _localStreamController.stream;

  // ICE candidate 缓存：在远程描述设置之前收到的 candidates 会被缓存
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteDescriptionSet = false;

  WebRTCService(this._signalingService) {
    _setupSignalingListeners();
  }

  /// 设置信令监听
  void _setupSignalingListeners() {
    _signalingService.messageStream.listen((message) {
      switch (message.type) {
        case SignalingMessageType.answer:
          _handleAnswer(message);
          break;
        case SignalingMessageType.candidate:
          _handleCandidate(message);
          break;
        case SignalingMessageType.connected:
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
    // 如果已有连接且不需要强制重新初始化，则跳过
    if (_peerConnection != null && !forceReinitialize) {
      debugPrint('WebRTC连接已存在，跳过初始化');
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
          debugPrint('关闭旧 PeerConnection 时出错: $e');
        }
        _peerConnection = null;
      }
      
      if (_localStream != null) {
        try {
          await _localStream!.dispose();
        } catch (e) {
          debugPrint('释放本地流时出错: $e');
        }
        _localStream = null;
      }
      
      for (var stream in _remoteStreams) {
        try {
          await stream.dispose();
        } catch (e) {
          debugPrint('释放远程流时出错: $e');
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
      'bundlePolicy': 'max-bundle', // 捆绑策略：最大化捆绑
      'rtcpMuxPolicy': 'require',   // 要求RTCP复用
    };

    _peerConnection = await createPeerConnection(configuration);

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
      if (event.streams.isNotEmpty) {
        final stream = event.streams[0];
        final track = event.track;
        
        // 检查流是否已经存在，避免重复添加
        if (!_remoteStreams.contains(stream)) {
          _remoteStreams.add(stream);
          
          // 记录收到的音频/视频流
          final audioTracks = stream.getAudioTracks();
          final videoTracks = stream.getVideoTracks();
          
          if (track.kind == 'audio') {
            debugPrint('📥 [音频接收] 收到远程音频流 - 流ID: ${stream.id}, 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}, 音频轨道数: ${audioTracks.length}');
          } else if (track.kind == 'video') {
            debugPrint('📥 [视频接收] 收到远程视频流 - 流ID: ${stream.id}, 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}, 视频轨道数: ${videoTracks.length}');
          } else {
            debugPrint('📥 [媒体接收] 收到远程媒体流 - 流ID: ${stream.id}, 轨道类型: ${track.kind}, 轨道ID: ${track.id}');
          }
          
          // 延迟通知，避免频繁触发
          Future.delayed(const Duration(milliseconds: 100), () {
            _remoteStreamController.add(List.from(_remoteStreams));
            debugPrint('📥 [音频接收] 远程流已添加到列表 - 流ID: ${stream.id}, 当前远程流总数: ${_remoteStreams.length}');
          });
        } else {
          debugPrint('📥 [音频接收] 远程流已存在，跳过添加 - 流ID: ${stream.id}');
        }
      }
    };

    // 获取本地媒体流（只获取音频，不获取视频）
    await _getUserMedia();
  }

  /// 获取用户媒体（只获取音频，不获取视频）
  Future<void> _getUserMedia() async {
    try {
      // 配置详细的音频约束以提升音质
      // 启用音频处理功能：回声消除、噪声抑制、自动增益控制
      final constraints = <String, dynamic>{
        'audio': {
          'echoCancellation': true,      // 回声消除
          'noiseSuppression': true,      // 噪声抑制
          'autoGainControl': true,       // 自动增益控制
          'sampleRate': 48000,           // 采样率 48kHz（高质量）
          'channelCount': 1,             // 单声道（可改为2为立体声）
          'latency': 0.01,               // 低延迟（10ms）
          'sampleSize': 16,              // 16位采样
        },
        'video': false, // 不获取视频
      };

      debugPrint('📤 [音频传输] 开始获取本地媒体流 - 音频约束: ${constraints['audio']}');
      
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);

      if (_localStream == null) {
        debugPrint('❌ [音频传输] 获取本地媒体流失败 - 流为null');
        throw Exception('无法获取音频流：设备可能不可用或权限被拒绝');
      }
      
      debugPrint('✅ [音频传输] 成功获取本地媒体流 - 流ID: ${_localStream!.id}');

      // 将本地流添加到 PeerConnection
      final audioTracks = _localStream!.getAudioTracks();
      final videoTracks = _localStream!.getVideoTracks();
      
      debugPrint('📤 [音频传输] 开始传输本地音频流 - 流ID: ${_localStream!.id}, 音频轨道数: ${audioTracks.length}, 视频轨道数: ${videoTracks.length}');
      
      _localStream!.getTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
        if (track.kind == 'audio') {
          debugPrint('📤 [音频传输] 添加音频轨道到PeerConnection - 轨道ID: ${track.id}, 轨道标签: ${track.label}, 已启用: ${track.enabled}');
        }
      });

      // 延迟通知，避免频繁触发
      Future.delayed(const Duration(milliseconds: 100), () {
        _localStreamController.add(_localStream);
        debugPrint('📤 [音频传输] 本地音频流已准备就绪 - 流ID: ${_localStream!.id}');
      });
    } catch (e) {
      // 详细错误处理
      String errorMessage = '无法访问麦克风';
      
      if (e.toString().contains('NotFoundError') || e.toString().contains('NotFound')) {
        errorMessage = '未找到麦克风设备。\n请检查：\n1. 设备是否已连接\n2. 系统设置 > 隐私与安全性 > 麦克风 中是否已授权';
      } else if (e.toString().contains('NotAllowedError') || e.toString().contains('Permission')) {
        errorMessage = '权限被拒绝。\n请在系统设置 > 隐私与安全性 > 麦克风 中授权此应用';
      } else if (e.toString().contains('NotReadableError')) {
        errorMessage = '设备被其他应用占用。\n请关闭其他使用麦克风的应用后重试';
      }
      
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
      debugPrint('检测到已存在的连接，重新初始化以创建新的 offer');
      await initialize(forceReinitialize: true);
    }

    try {
      final offer = await _peerConnection!.createOffer();
      await _peerConnection!.setLocalDescription(offer);

      _signalingService.sendOffer(offer.sdp ?? '', offer.type ?? 'offer');
    } catch (e) {
      debugPrint('创建 offer 失败: $e');
      rethrow;
    }
  }

  /// 处理 answer
  Future<void> _handleAnswer(SignalingMessage message) async {
    if (_peerConnection == null) {
      debugPrint('PeerConnection 不存在，忽略 answer');
      return;
    }

    // 检查远程描述是否已经设置，避免重复设置
    if (_remoteDescriptionSet) {
      debugPrint('远程描述已设置，忽略重复的 answer');
      return;
    }

    final sdp = message.data['sdp'] as String;
    final type = message.data['type'] as String;

    if (sdp.isEmpty) {
      debugPrint('收到空的 SDP，忽略 answer');
      return;
    }

    try {
      await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(sdp, type),
      );
      _remoteDescriptionSet = true;
      debugPrint('远程描述已设置，处理 ${_pendingCandidates.length} 个缓存的 candidates');
      
      // 处理所有缓存的 candidates
      for (var candidate in _pendingCandidates) {
        try {
          await _peerConnection!.addCandidate(candidate);
        } catch (e) {
          debugPrint('添加缓存的 candidate 失败: $e');
        }
      }
      _pendingCandidates.clear();
    } catch (e) {
      debugPrint('设置远程描述失败: $e');
      // 如果设置失败，重置状态，允许下次重试
      _remoteDescriptionSet = false;
      // 不重新抛出异常，避免影响其他功能
      // rethrow;
    }
  }

  /// 处理 ICE candidate
  Future<void> _handleCandidate(SignalingMessage message) async {
    if (_peerConnection == null) return;

    final candidate = message.data['candidate'] as String;
    final sdpMLineIndex = message.data['sdpMLineIndex'] as int? ?? 0;
    final sdpMid = message.data['sdpMid'] as String? ?? '';

    final rtcCandidate = RTCIceCandidate(candidate, sdpMid, sdpMLineIndex);

    // 检查远程描述是否已设置
    // 如果未设置，将 candidate 缓存起来，等远程描述设置后再处理
    if (!_remoteDescriptionSet) {
      debugPrint('远程描述尚未设置，缓存 candidate: $candidate');
      _pendingCandidates.add(rtcCandidate);
      return;
    }

    // 远程描述已设置，可以直接添加 candidate
    try {
      await _peerConnection!.addCandidate(rtcCandidate);
    } catch (e) {
      debugPrint('添加 candidate 失败: $e');
      // 如果添加失败，尝试缓存（可能是其他原因导致远程描述状态不一致）
      if (!_pendingCandidates.contains(rtcCandidate)) {
        _pendingCandidates.add(rtcCandidate);
        debugPrint('添加 candidate 失败，已缓存: $candidate');
      }
    }
  }

  /// 切换静音
  Future<void> toggleMute() async {
    if (_localStream == null) {
      debugPrint('⚠️ [音频传输] 切换静音失败 - 本地流不存在');
      return;
    }

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      final audioTrack = audioTracks.first;
      final currentEnabled = audioTrack.enabled;
      final newEnabled = !currentEnabled;
      
      // 先更新轨道状态
      audioTrack.enabled = newEnabled;
      debugPrint('📤 [音频传输] 切换麦克风状态 - 轨道ID: ${audioTrack.id}, 从 ${currentEnabled ? "开启" : "静音"} 切换到 ${newEnabled ? "开启" : "静音"}');
      
      // 立即发送信令消息（同步发送，确保实时性）
      // 麦克风开启时（newEnabled = true），isMuted 应该是 false（未静音）
      // 麦克风关闭时（newEnabled = false），isMuted 应该是 true（静音）
      // 所以发送 !newEnabled，即切换后的静音状态
      _signalingService.sendMuteStatus(!newEnabled);
    } else {
      debugPrint('⚠️ [音频传输] 切换静音失败 - 没有音频轨道');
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

  /// 清理资源
  Future<void> dispose() async {
    await _localStream?.dispose();
    _localStream = null;

    for (var stream in _remoteStreams) {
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

    await _remoteStreamController.close();
    await _localStreamController.close();
  }
}

