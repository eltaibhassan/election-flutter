import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/screens/home/stages/stages/widget/confirm_request.dart';
import 'package:election/utils/constants/candidate_status.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Confirm or withdraw the nomination of the voter I act for. The principal is
/// absent, so their record is not in the attended-voters list: it is shown
/// here, by name. Only the principal's OWN nomination is touched, and each
/// action asks for an explicit confirmation naming both the action and the
/// voter. Withdrawal carries an extra "cannot be undone" warning.
class RepresentedCandidacyCard extends StatelessWidget {
  const RepresentedCandidacyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final delegation = ElectoralProfileController.instance;
    return Obx(() {
      final d = delegation.selectedDelegation;
      if (d == null) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final candidacy = d.candidacy;
      final blocked = delegation.blocked;
      final cvRequired =
          ElectionSettingController.instance.electionSettings?.cvRequired ==
          true;
      final missingCv = cvRequired && !candidacy.hasCv;
      final busy = VoterController.instance.isUpdating.value;
      return Padding(
        key: const Key('represented-candidacy'),
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: theme.colorScheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'candidacy_of'.trParams({'name': d.principalName}),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                if (!candidacy.awaitingConfirmation)
                  Text(
                    'candidacy_nothing_to_confirm'.trParams({
                      'name': d.principalName,
                    }),
                    key: const Key('candidacy-none'),
                  )
                else ...[
                  if (missingCv)
                    Text(
                      'candidacy_needs_cv'.trParams({'name': d.principalName}),
                      key: const Key('candidacy-needs-cv'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MyElevatedButton(
                        key: const Key('represented-confirm'),
                        vpadding: 2,
                        iconData: Icons.verified_outlined,
                        color: Colors.green,
                        lable: 'confirm'.tr,
                        onPressed: blocked || busy || missingCv
                            ? null
                            : () => showDialog(
                                context: context,
                                builder: (_) => ConfirmRequest(
                                  title: 'confirm'.tr,
                                  content: withDelegatedSummary(
                                    DelegatedAction.confirm,
                                    'candidacy_confirm_warning'.trParams({
                                      'name': d.principalName,
                                    }),
                                  ),
                                  onPressed: () => VoterController.instance
                                      .actOnRepresentedCandidacy(
                                        status: CandidateStatus.confirmed,
                                      ),
                                ),
                              ),
                      ),
                      MyElevatedButton(
                        key: const Key('represented-withdraw'),
                        vpadding: 2,
                        iconData: Icons.verified_rounded,
                        color: Colors.red,
                        lable: 'withdraw'.tr,
                        onPressed: blocked || busy
                            ? null
                            : () => showDialog(
                                context: context,
                                builder: (_) => ConfirmRequest(
                                  title: 'withdraw'.tr,
                                  content: withDelegatedSummary(
                                    DelegatedAction.withdraw,
                                    'candidacy_withdraw_warning'.trParams({
                                      'name': d.principalName,
                                    }),
                                  ),
                                  onPressed: () => VoterController.instance
                                      .actOnRepresentedCandidacy(
                                        status: CandidateStatus.withdrawn,
                                      ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}
