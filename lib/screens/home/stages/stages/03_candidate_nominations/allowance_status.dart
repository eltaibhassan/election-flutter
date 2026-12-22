import 'package:election/controllers/voters_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class NominationAllowanceStatus extends StatelessWidget {
  const NominationAllowanceStatus({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final allowance = VoterController.instance.participationAllowance;
    return Text(
      allowance == null
          ? 'shared_allowance_unavailable'.tr
          : 'shared_allowance_remaining'.trParams({
              'remaining': '${allowance.remainingCount}',
              'limit': '${allowance.voteCount}',
            }),
      key: const Key('shared-nomination-allowance'),
    );
  });
}
