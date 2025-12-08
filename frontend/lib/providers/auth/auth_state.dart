import 'package:freezed_annotation/freezed_annotation.dart';
import '../../models/user.dart';

part 'auth_state.freezed.dart';

/// 认证状态
@freezed
class AuthState with _$AuthState {
  const factory AuthState({
    User? currentUser,
    @Default(false) bool isLoading,
    String? error,
    @Default(false) bool isLoggedIn,
  }) = _AuthState;
}








