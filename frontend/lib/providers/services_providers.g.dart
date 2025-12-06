// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'services_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$authServiceHash() => r'3526ef08261ba43942e577eec849769209616101';

/// AuthService Provider（keepAlive 确保服务实例持续存在）
///
/// Copied from [authService].
@ProviderFor(authService)
final authServiceProvider = Provider<AuthService>.internal(
  authService,
  name: r'authServiceProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$authServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef AuthServiceRef = ProviderRef<AuthService>;
String _$apiServiceHash() => r'00c275b19e34437b537dedeb65b65f34c97b0112';

/// ApiService Provider
///
/// Copied from [apiService].
@ProviderFor(apiService)
final apiServiceProvider = AutoDisposeProvider<ApiService>.internal(
  apiService,
  name: r'apiServiceProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$apiServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef ApiServiceRef = AutoDisposeProviderRef<ApiService>;
String _$signalingServiceHash() => r'3f4fe5679b2a7ecde87ceb4ea5d518e8575134a1';

/// SignalingService Provider
///
/// Copied from [signalingService].
@ProviderFor(signalingService)
final signalingServiceProvider = AutoDisposeProvider<SignalingService>.internal(
  signalingService,
  name: r'signalingServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$signalingServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef SignalingServiceRef = AutoDisposeProviderRef<SignalingService>;
String _$webrtcServiceHash() => r'91c52b5133e2f1cd221fc66e14ea04591f7f7c3b';

/// WebRTCService Provider
///
/// Copied from [webrtcService].
@ProviderFor(webrtcService)
final webrtcServiceProvider = AutoDisposeProvider<WebRTCService>.internal(
  webrtcService,
  name: r'webrtcServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$webrtcServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef WebrtcServiceRef = AutoDisposeProviderRef<WebRTCService>;
String _$settingsServiceHash() => r'95f01e6a33f7fbafdcb42b6855a64b0fd7eb39f7';

/// SettingsService Provider
///
/// Copied from [settingsService].
@ProviderFor(settingsService)
final settingsServiceProvider = AutoDisposeProvider<SettingsService>.internal(
  settingsService,
  name: r'settingsServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$settingsServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef SettingsServiceRef = AutoDisposeProviderRef<SettingsService>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
