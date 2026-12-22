import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/utils/widget/electoral_progress.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class NominationAllowanceStatus extends StatelessWidget {
  const NominationAllowanceStatus({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final controller = VoterController.instance;
    final delegation = ElectoralProfileController.instance;
    final allowance = controller.participationAllowance;
    final represented = delegation.representedId(
      UserController.instance.userInfo.value?.id,
    );
    return KeyedSubtree(
      key: ValueKey(represented),
      child: ElectoralProgress(
        key: const Key('shared-nomination-allowance'),
        label: 'electoral_progress_nomination'.tr,
        usedCount: allowance == null
            ? null
            : allowance.nominationCount + allowance.endorsementCount,
        maxCount: allowance?.voteCount,
        loading: controller.isLoading,
        unavailable:
            controller.errorKey.value != null ||
            delegation.blocked ||
            represented == null,
      ),
    );
  });
}
