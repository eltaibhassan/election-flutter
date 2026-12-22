import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/utils/widget/electoral_progress.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class VotingProgress extends StatelessWidget {
  const VotingProgress({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final voters = VoterController.instance;
    final settings = ElectionSettingController.instance;
    final delegation = DelegationController.instance;
    return ElectoralProgress(
      key: ValueKey(delegation.selectedDelegationId.value ?? 'self'),
      label: 'electoral_progress_voting'.tr,
      usedCount: voters.selectedVoters.length,
      // Use the same effective maximum (including the existing legacy fallback) as selection.
      maxCount: settings.electionSettings?.maxSelections,
      loading: settings.isLoading,
      unavailable: settings.errorKey.value != null || delegation.blocked,
    );
  });
}
