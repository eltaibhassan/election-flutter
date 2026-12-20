import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/attendance_policy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

/// Builds the stage only after checking attendance, so its lists and actions
/// cannot mount underneath the attendance message.
class StageAttendanceGuard extends StatelessWidget {
  const StageAttendanceGuard({
    super.key,
    required this.stage,
    required this.attendedStatus,
    required this.builder,
    this.deniedByServer = false,
  });

  final StageModel? stage;
  final AttendedStatus? attendedStatus;
  final bool deniedByServer;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    if (deniedByServer ||
        isStageAttendanceBlocked(stage, attendedStatus) ||
        (stage == null && attendedStatus != AttendedStatus.attended)) {
      return Center(child: Text('attend_required'.tr));
    }
    return builder(context);
  }
}
