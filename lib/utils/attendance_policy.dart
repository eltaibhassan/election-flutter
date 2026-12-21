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

/// Home access is blocked until attendance is confirmed. A missing stage
/// still requires attendance first, so the stage-empty message stays hidden.
bool isAttendanceAccessBlocked({
  required StageModel? stage,
  required AttendedStatus? attendedStatus,
  bool deniedByServer = false,
}) =>
    deniedByServer ||
    isStageAttendanceBlocked(stage, attendedStatus) ||
    (stage == null && attendedStatus != AttendedStatus.attended);
