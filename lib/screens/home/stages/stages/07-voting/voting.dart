import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/home/stages/stages/07-voting/voting_tile.dart';
import 'package:election/screens/home/stages/stages/07-voting/voting_progress.dart';
import 'package:election/screens/home/stages/stages/widget/confirm_request.dart';
import 'package:election/screens/home/stages/stages/widget/stage_header.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class Voting extends StatelessWidget {
  const Voting({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
      child: Column(
        children: [
          HeaderSection(
            title: "voting".tr,
            subtitle: "يرجى اختيار جميع المرشحين الذين ترغب في لتصويت لهم",

            isDark: isDark,
            cs: cs,
            child: Obx(() {
              final selectedVoters = VoterController.instance.selectedVoters;
              final delegation = ElectoralProfileController.instance;
              final onBehalf = delegation.isDelegated;
              final represented = delegation.selectedDelegation;
              // Voting status of the REPRESENTED voter: the principal's own ballot
              // when delegated, never the proxy's.
              final hasVoted = onBehalf
                  ? delegation.activeVoted
                  : UserController.instance.userInfo.value?.voteStatus ==
                        VoteStatus.voted;
              final voteCount =
                  ElectionSettingController
                      .instance
                      .electionSettings
                      ?.maxSelections ??
                  0;
              if (hasVoted) {
                return Chip(
                  avatar: const Icon(Icons.how_to_vote_rounded, size: 18),
                  label: Text(
                    onBehalf
                        ? 'electoral_profile_voted_for'.trParams({
                            'name': represented?.principalName ?? '',
                          })
                        : 'you_have_already_voted'.tr,
                  ),
                );
              }
              final title = selectedVoters.length == voteCount
                  ? 'submit_votes'.tr
                  : 'alert'.tr;
              final baseMessage = selectedVoters.length < voteCount
                  ? '${"your_selection".tr} ${selectedVoters.length} ${"candidate".tr}  ${"you_must_choose".tr} $voteCount ${"cannot_undo_your_vote".tr}'
                  : '${"are_you_sure_you_want_to_submit_your_votes".tr} ${"cannot_undo_your_vote".tr}';
              // The represented voter is named in the confirmation itself.
              // Before submitting: whose ballot it is (own or delegated) and how many.
              final message = represented == null
                  ? '${'electoral_profile_voting_as_self'.trParams({'name': UserController.instance.userInfo.value?.fullName ?? ''})}\n\n$baseMessage'
                  : '${withDelegatedSummary(DelegatedAction.vote, 'delegation_confirm_vote_for'.trParams({'name': represented.principalName}))}\n\n$baseMessage';
              if (onBehalf && (represented == null || delegation.blocked)) {
                // The chosen delegation vanished or is not usable right now (for
                // example the principal is present): nothing can be submitted and the
                // selector says why. The voter must choose again.
                return const SizedBox.shrink();
              }
              return VoterController.instance.selectedVoters.isNotEmpty &&
                      !VoterController.instance.ballotReviewRequired.value
                  ? MyElevatedButton(
                      vpadding: 4,
                      loading: VoterController.instance.isUpdating.value,
                      iconData: Icons.check_rounded,
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) {
                            return ConfirmRequest(
                              title: title,
                              content: message,
                              onPressed: () async {
                                await VoterController.instance.submitVoting(
                                  data: {
                                    "candidateIds": selectedVoters.toList(),
                                    ...delegation.delegationFields,
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                      lable: VoterController.instance.voteOutcomeUnknown.value
                          ? "check_vote_status".tr
                          : "submit_votes".tr,
                    )
                  : SizedBox.shrink();
            }),
          ),
          const SizedBox(height: 14),
          Obx(
            () => VoterController.instance.ballotReviewRequired.value
                ? Column(
                    children: [
                      Text('selection_changed_review'.tr),
                      TextButton(
                        onPressed: () =>
                            VoterController
                                    .instance
                                    .ballotReviewRequired
                                    .value =
                                false,
                        child: Text('reviewed_selection'.tr),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const VotingProgress(),
          Expanded(child: _buildVotersList(context)),
        ],
      ),
    );
  }

  Widget _buildVotersList(BuildContext context) {
    return Obx(() {
      final voters = VoterController.instance.voters?.data ?? [];
      if (VoterController.instance.errorKey.value != null) {
        return ApiFailure(
          message: VoterController.instance.errorKey.value!,
          onRetry: VoterController.instance.getVoters,
        );
      }
      return RefreshIndicator(
        onRefresh: VoterController.instance.refreshApp,
        child: VoterController.instance.isLoading
            ? const LoadingList()
            : ListView.separated(
                itemCount: voters.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final voter = voters[i];
                  return Obx(
                    () => VotingTile(
                      voter: voter,
                      index: i + 1,
                      listIndex: i,
                      isSelected: VoterController.instance.isSelected(voter.id),
                      onChanged: (value) {
                        if (value == true) {
                          VoterController.instance.toggleVoter(voter.id);
                        } else {
                          VoterController.instance.toggleVoter(voter.id);
                        }
                        VoterController.instance.selectedVoters.refresh();
                      },
                    ),
                  );
                },
              ),
      );
    });
  }
}
