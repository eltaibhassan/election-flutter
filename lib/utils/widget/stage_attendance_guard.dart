import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/attendance_policy.dart';
import 'package:election/utils/constants/color.dart';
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
    this.onRefresh,
    this.blockedAction,
    this.blockedExtra,
  });

  final StageModel? stage;
  final AttendedStatus? attendedStatus;
  final bool deniedByServer;
  final WidgetBuilder builder;
  final Future<void> Function()? onRefresh;

  /// Shown directly under the attendance message while access is blocked
  /// (e.g. the "Delegate a Voter" button). It never replaces the message and
  /// is not built when the stage is accessible.
  final Widget? blockedAction;

  /// Shown under the message card while blocked (delegation status).
  final Widget? blockedExtra;

  @override
  Widget build(BuildContext context) {
    if (isAttendanceAccessBlocked(
      stage: stage,
      attendedStatus: attendedStatus,
      deniedByServer: deniedByServer,
    )) {
      return _AttendanceRequiredAlert(
        onRefresh: onRefresh,
        action: blockedAction,
        extra: blockedExtra,
      );
    }
    return builder(context);
  }
}

class _AttendanceRequiredAlert extends StatelessWidget {
  const _AttendanceRequiredAlert({this.onRefresh, this.action, this.extra});

  final Future<void> Function()? onRefresh;
  final Widget? action;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF1F2A37);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF5B6775);
    final cardColor = isDark ? DarkThemeColor.primaryDark : Colors.white;

    final alert = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: myPrimary.withValues(alpha: 0.16)),
              boxShadow: [
                BoxShadow(
                  color: myPrimary.withValues(alpha: isDark ? 0.22 : 0.12),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [myPrimary, Color(0xFF3A7396)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: myPrimary.withValues(alpha: 0.28),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.how_to_reg_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'attend_required'.tr,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: titleColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'attend_required_desc'.tr,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: bodyColor, height: 1.5),
                  ),
                  ?action,
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final extraWidget = extra == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: extra,
          );
    final refresh = onRefresh;
    if (refresh == null) {
      if (extraWidget == null) return alert;
      return SingleChildScrollView(
        child: Column(children: [alert, extraWidget]),
      );
    }

    return RefreshIndicator(
      color: myPrimary,
      onRefresh: refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: alert,
          ),
          ?extraWidget,
        ],
      ),
    );
  }
}
