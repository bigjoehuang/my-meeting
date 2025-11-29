import 'dart:async';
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
          print('WebSocket 连接成功');
          break;
        default:
          break;
      }
    });
  }

  /// 初始化 WebRTC 连接
  Future<void> initialize() async {
    // 创建 PeerConnection 配置
    final configuration = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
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
        if (!_remoteStreams.contains(stream)) {
          _remoteStreams.add(stream);
          _remoteStreamController.add(List.from(_remoteStreams));
        }
      }
    };

    // 获取本地媒体流
    await _getUserMedia();
  }

  /// 获取用户媒体（摄像头和麦克风）
  Future<void> _getUserMedia() async {
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': {
        'facingMode': 'user',
      },
    });

    // 将本地流添加到 PeerConnection
    _localStream!.getTracks().forEach((track) {
      _peerConnection!.addTrack(track, _localStream!);
    });

    _localStreamController.add(_localStream);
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

