// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'meeting_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

/// @nodoc
mixin _$MeetingState {
  Meeting? get currentMeeting => throw _privateConstructorUsedError;
  Invitation? get currentInvitation => throw _privateConstructorUsedError;
  bool get isLoading => throw _privateConstructorUsedError;
  String? get error => throw _privateConstructorUsedError;
  bool get isInMeeting => throw _privateConstructorUsedError;
  List<Participant> get participants => throw _privateConstructorUsedError;
  int? get currentSpeaker => throw _privateConstructorUsedError;

  /// Create a copy of MeetingState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $MeetingStateCopyWith<MeetingState> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $MeetingStateCopyWith<$Res> {
  factory $MeetingStateCopyWith(
          MeetingState value, $Res Function(MeetingState) then) =
      _$MeetingStateCopyWithImpl<$Res, MeetingState>;
  @useResult
  $Res call(
      {Meeting? currentMeeting,
      Invitation? currentInvitation,
      bool isLoading,
      String? error,
      bool isInMeeting,
      List<Participant> participants,
      int? currentSpeaker});
}

/// @nodoc
class _$MeetingStateCopyWithImpl<$Res, $Val extends MeetingState>
    implements $MeetingStateCopyWith<$Res> {
  _$MeetingStateCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of MeetingState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? currentMeeting = freezed,
    Object? currentInvitation = freezed,
    Object? isLoading = null,
    Object? error = freezed,
    Object? isInMeeting = null,
    Object? participants = null,
    Object? currentSpeaker = freezed,
  }) {
    return _then(_value.copyWith(
      currentMeeting: freezed == currentMeeting
          ? _value.currentMeeting
          : currentMeeting // ignore: cast_nullable_to_non_nullable
              as Meeting?,
      currentInvitation: freezed == currentInvitation
          ? _value.currentInvitation
          : currentInvitation // ignore: cast_nullable_to_non_nullable
              as Invitation?,
      isLoading: null == isLoading
          ? _value.isLoading
          : isLoading // ignore: cast_nullable_to_non_nullable
              as bool,
      error: freezed == error
          ? _value.error
          : error // ignore: cast_nullable_to_non_nullable
              as String?,
      isInMeeting: null == isInMeeting
          ? _value.isInMeeting
          : isInMeeting // ignore: cast_nullable_to_non_nullable
              as bool,
      participants: null == participants
          ? _value.participants
          : participants // ignore: cast_nullable_to_non_nullable
              as List<Participant>,
      currentSpeaker: freezed == currentSpeaker
          ? _value.currentSpeaker
          : currentSpeaker // ignore: cast_nullable_to_non_nullable
              as int?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$MeetingStateImplCopyWith<$Res>
    implements $MeetingStateCopyWith<$Res> {
  factory _$$MeetingStateImplCopyWith(
          _$MeetingStateImpl value, $Res Function(_$MeetingStateImpl) then) =
      __$$MeetingStateImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call(
      {Meeting? currentMeeting,
      Invitation? currentInvitation,
      bool isLoading,
      String? error,
      bool isInMeeting,
      List<Participant> participants,
      int? currentSpeaker});
}

/// @nodoc
class __$$MeetingStateImplCopyWithImpl<$Res>
    extends _$MeetingStateCopyWithImpl<$Res, _$MeetingStateImpl>
    implements _$$MeetingStateImplCopyWith<$Res> {
  __$$MeetingStateImplCopyWithImpl(
      _$MeetingStateImpl _value, $Res Function(_$MeetingStateImpl) _then)
      : super(_value, _then);

  /// Create a copy of MeetingState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? currentMeeting = freezed,
    Object? currentInvitation = freezed,
    Object? isLoading = null,
    Object? error = freezed,
    Object? isInMeeting = null,
    Object? participants = null,
    Object? currentSpeaker = freezed,
  }) {
    return _then(_$MeetingStateImpl(
      currentMeeting: freezed == currentMeeting
          ? _value.currentMeeting
          : currentMeeting // ignore: cast_nullable_to_non_nullable
              as Meeting?,
      currentInvitation: freezed == currentInvitation
          ? _value.currentInvitation
          : currentInvitation // ignore: cast_nullable_to_non_nullable
              as Invitation?,
      isLoading: null == isLoading
          ? _value.isLoading
          : isLoading // ignore: cast_nullable_to_non_nullable
              as bool,
      error: freezed == error
          ? _value.error
          : error // ignore: cast_nullable_to_non_nullable
              as String?,
      isInMeeting: null == isInMeeting
          ? _value.isInMeeting
          : isInMeeting // ignore: cast_nullable_to_non_nullable
              as bool,
      participants: null == participants
          ? _value._participants
          : participants // ignore: cast_nullable_to_non_nullable
              as List<Participant>,
      currentSpeaker: freezed == currentSpeaker
          ? _value.currentSpeaker
          : currentSpeaker // ignore: cast_nullable_to_non_nullable
              as int?,
    ));
  }
}

/// @nodoc

class _$MeetingStateImpl implements _MeetingState {
  const _$MeetingStateImpl(
      {this.currentMeeting,
      this.currentInvitation,
      this.isLoading = false,
      this.error,
      this.isInMeeting = false,
      final List<Participant> participants = const [],
      this.currentSpeaker})
      : _participants = participants;

  @override
  final Meeting? currentMeeting;
  @override
  final Invitation? currentInvitation;
  @override
  @JsonKey()
  final bool isLoading;
  @override
  final String? error;
  @override
  @JsonKey()
  final bool isInMeeting;
  final List<Participant> _participants;
  @override
  @JsonKey()
  List<Participant> get participants {
    if (_participants is EqualUnmodifiableListView) return _participants;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_participants);
  }

  @override
  final int? currentSpeaker;

  @override
  String toString() {
    return 'MeetingState(currentMeeting: $currentMeeting, currentInvitation: $currentInvitation, isLoading: $isLoading, error: $error, isInMeeting: $isInMeeting, participants: $participants, currentSpeaker: $currentSpeaker)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$MeetingStateImpl &&
            (identical(other.currentMeeting, currentMeeting) ||
                other.currentMeeting == currentMeeting) &&
            (identical(other.currentInvitation, currentInvitation) ||
                other.currentInvitation == currentInvitation) &&
            (identical(other.isLoading, isLoading) ||
                other.isLoading == isLoading) &&
            (identical(other.error, error) || other.error == error) &&
            (identical(other.isInMeeting, isInMeeting) ||
                other.isInMeeting == isInMeeting) &&
            const DeepCollectionEquality()
                .equals(other._participants, _participants) &&
            (identical(other.currentSpeaker, currentSpeaker) ||
                other.currentSpeaker == currentSpeaker));
  }

  @override
  int get hashCode => Object.hash(
      runtimeType,
      currentMeeting,
      currentInvitation,
      isLoading,
      error,
      isInMeeting,
      const DeepCollectionEquality().hash(_participants),
      currentSpeaker);

  /// Create a copy of MeetingState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$MeetingStateImplCopyWith<_$MeetingStateImpl> get copyWith =>
      __$$MeetingStateImplCopyWithImpl<_$MeetingStateImpl>(this, _$identity);
}

abstract class _MeetingState implements MeetingState {
  const factory _MeetingState(
      {final Meeting? currentMeeting,
      final Invitation? currentInvitation,
      final bool isLoading,
      final String? error,
      final bool isInMeeting,
      final List<Participant> participants,
      final int? currentSpeaker}) = _$MeetingStateImpl;

  @override
  Meeting? get currentMeeting;
  @override
  Invitation? get currentInvitation;
  @override
  bool get isLoading;
  @override
  String? get error;
  @override
  bool get isInMeeting;
  @override
  List<Participant> get participants;
  @override
  int? get currentSpeaker;

  /// Create a copy of MeetingState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$MeetingStateImplCopyWith<_$MeetingStateImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
