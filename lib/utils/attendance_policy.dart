import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';

/// Only explicit attendance grants access. A missing profile never proves it.
/// VoteStatus deliberately plays no part in this decision.
bool isStageAttendanceBlocked(
  StageModel? stage,
  AttendedStatus? attendedStatus,
) =>
    stage != null &&
    stage.attendRequired &&
    attendedStatus != AttendedStatus.attended;
