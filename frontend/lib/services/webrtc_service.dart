import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'signaling_service.dart';

/// WebRTC 服务
/// 管理 WebRTC 连接和媒体流
class WebRTCService {
  final SignalingService _signalingService;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  final List<MediaStream> _remoteStreams = [];
  
  // 远程流控制器
  final _remoteStreamController = StreamController<List<MediaStream>>.broadcast();
  Stream<List<MediaStream>> get remoteStreamsStream => _remoteStreamController.stream;

  // 本地流控制器
  final _localStreamController = StreamController<MediaStream?>.broadcast();
  Stream<MediaStream?> get localStreamStream => _localStreamController.stream;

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
    if (forceReinitialize) {
      if (_peerConnection != null) {
        await _peerConnection!.close();
        _peerConnection = null;
      }
      if (_localStream != null) {
        await _localStream!.dispose();
        _localStream = null;
      }
      for (var stream in _remoteStreams) {
        await stream.dispose();
      }
      _remoteStreams.clear();
    }
    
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
        // 检查流是否已经存在，避免重复添加
        if (!_remoteStreams.contains(stream)) {
          _remoteStreams.add(stream);
          // 延迟通知，避免频繁触发
          Future.delayed(const Duration(milliseconds: 100), () {
            _remoteStreamController.add(List.from(_remoteStreams));
          });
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

      _localStream = await navigator.mediaDevices.getUserMedia(constraints);

      if (_localStream == null) {
        throw Exception('无法获取音频流：设备可能不可用或权限被拒绝');
      }

      // 将本地流添加到 PeerConnection
      _localStream!.getTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
      });

      // 延迟通知，避免频繁触发
      Future.delayed(const Duration(milliseconds: 100), () {
        _localStreamController.add(_localStream);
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

    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    _signalingService.sendOffer(offer.sdp ?? '', offer.type ?? 'offer');
  }

  /// 处理 answer
  Future<void> _handleAnswer(SignalingMessage message) async {
    if (_peerConnection == null) return;

    final sdp = message.data['sdp'] as String;
    final type = message.data['type'] as String;

    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(sdp, type),
    );
  }

  /// 处理 ICE candidate
  Future<void> _handleCandidate(SignalingMessage message) async {
    if (_peerConnection == null) return;

    final candidate = message.data['candidate'] as String;
    final sdpMLineIndex = message.data['sdpMLineIndex'] as int? ?? 0;
    final sdpMid = message.data['sdpMid'] as String? ?? '';

    await _peerConnection!.addCandidate(
      RTCIceCandidate(candidate, sdpMid, sdpMLineIndex),
    );
  }

  /// 切换静音
  Future<void> toggleMute() async {
    if (_localStream == null) return;

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      final audioTrack = audioTracks.first;
      final currentEnabled = audioTrack.enabled;
      audioTrack.enabled = !currentEnabled;
      _signalingService.sendMuteStatus(!currentEnabled);
    }
  }

  /// 强制静音（被主持人禁言时调用）
  Future<void> forceMute() async {
    if (_localStream == null) return;

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      final audioTrack = audioTracks.first;
      if (audioTrack.enabled) {
        audioTrack.enabled = false;
        // 不发送信令消息，因为这是被主持人强制禁言的
      }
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

    await _remoteStreamController.close();
    await _localStreamController.close();
  }
}

