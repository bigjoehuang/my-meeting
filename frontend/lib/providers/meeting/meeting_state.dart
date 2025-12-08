import 'package:freezed_annotation/freezed_annotation.dart';
import '../../models/meeting.dart';

part 'meeting_state.freezed.dart';

/// 会议状态
@freezed
class MeetingState with _$MeetingState {
  const factory MeetingState({
    Meeting? currentMeeting,
    Invitation? currentInvitation,
    @Default(false) bool isLoading,
    String? error,
    @Default(false) bool isInMeeting,
    @Default([]) List<Participant> participants,
    int? currentSpeaker,
  }) = _MeetingState;
}








