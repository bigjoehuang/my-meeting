import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../services/settings_service.dart';

part 'services_providers.g.dart';

/// AuthService Provider（keepAlive 确保服务实例持续存在）
@Riverpod(keepAlive: true)
AuthService authService(AuthServiceRef ref) {
  final service = AuthService();
  // 异步初始化，但不阻塞 build
  service.init().catchError((e) {
    // 初始化失败时的错误处理
  });
  return service;
}

/// ApiService Provider
@riverpod
ApiService apiService(ApiServiceRef ref) {
  final authService = ref.watch(authServiceProvider);
  return ApiService(authService);
}

/// SignalingService Provider
@riverpod
SignalingService signalingService(SignalingServiceRef ref) {
  final authService = ref.watch(authServiceProvider);
  return SignalingService(authService);
}

/// WebRTCService Provider
@riverpod
WebRTCService webrtcService(WebrtcServiceRef ref) {
  final signalingService = ref.watch(signalingServiceProvider);
  return WebRTCService(signalingService);
}

/// SettingsService Provider
@riverpod
SettingsService settingsService(SettingsServiceRef ref) {
  return SettingsService();
}

