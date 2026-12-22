import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/screens/home/stages/stages/widget/confirm_request.dart';
import 'package:election/screens/home/stages/stages/widget/candidate_details_screen.dart';
import 'package:election/screens/home/stages/stages/widget/name_status.dart';
import 'package:election/utils/constants/candidate_status.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class VotersTile extends StatelessWidget {
  final VotersModel voter;
  final int listIndex;
  final String subtitle;

  const VotersTile({
    super.key,
    required this.voter,
    required this.listIndex,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    final gradient = isLight
        ? [const Color(0xFFFFFFFF), const Color(0xFFF6F9FF)]
        : [const Color(0xFF13171C), const Color(0xFF1A2027)];

    final borderColor = isLight
        ? myPrimary.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.06);

    final shadowColor = isLight
        ? Colors.black.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.22);

    return InkWell(
      borderRadius: BorderRadius.circular(myRadius),
      onTap: () => Get.to(() => CandidateDetailsScreen(voter: voter)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(myRadius),
          color: Colors.red,

          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            // _AvatarSection(voter: voter),
            Hero(
              tag: voterAvatarHeroTag(voter.id, listIndex),
              child: cachedHightWidthNetworkImage(
                mediaUrl: voter.photoURL,
                width: 80,
                height: 80,
                radiusR: myRadius,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ContentSection(voter: voter, subtitle: subtitle),
            ),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}

class _ContentSection extends StatelessWidget {
  final VotersModel voter;
  final String subtitle;
  const _ContentSection({required this.voter, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 5),
        Text(
          voter.fullName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        SizedBox(height: 3),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildNominatedButton(context, voter),
            _buildSecondedButton(context, voter),
            _buildNominatedOrSecondedButton(context, voter),
          ],
        ),
      ],
    );
  }

  Widget _buildNominatedButton(BuildContext context, VotersModel voter) {
    if (voter.nominatedBy != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: TitleAndStatus(
            name: '${'from'.tr} (${voter.nominatedBy?.fullName ?? ''})',
            statusText: '${'nominated_by'.tr} ',
            statusColor: const Color.fromARGB(255, 51, 156, 53),
          ),
        ),
      );
    }
    return SizedBox.shrink();
  }

  Widget _buildSecondedButton(BuildContext context, VotersModel voter) {
    if (voter.secondedBy != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 0),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: TitleAndStatus(
            name: '${'from'.tr} (${voter.secondedBy?.fullName ?? ''})',
            statusText: '${'seconded_by'.tr} ',
            statusColor: const Color.fromARGB(255, 7, 106, 11),
          ),
        ),
      );
    }
    return SizedBox.shrink();
  }

  /// Whom the nomination or endorsement is made for: the principal of the
  /// chosen delegation, otherwise the signed-in voter. Every limit below
  /// applies to THAT voter, never to the authenticated proxy.
  String? get _actingId => ElectoralProfileController.instance.representedId(
    UserController.instance.userInfo.value?.id,
  );

  bool disableNominated() {
    if (ElectoralProfileController.instance.blocked) return true;
    if (voter.canbeCandidate == false) {
      return true;
    }
    return (VoterController.instance.participationAllowance?.remainingCount ??
            0) ==
        0;
  }

  bool disableSeconded() {
    if (ElectoralProfileController.instance.blocked) return true;
    final himself = voter.id == _actingId;
    if (himself) {
      return true;
    }
    final heNominatedHim =
        voter.nominatedBy != null && voter.nominatedBy?.id == _actingId;
    if (heNominatedHim) {
      return true;
    }
    return (VoterController.instance.participationAllowance?.remainingCount ??
            0) ==
        0;
  }

  Widget _buildNominatedOrSecondedButton(
    BuildContext context,
    VotersModel voter,
  ) {
    // Reactive: attendance or delegation changes re-evaluate every button.
    return Obx(() {
      ElectoralProfileController.instance.selectedDelegationId.value;
      DelegationController.instance.data.value;
      return _actionButton(context, voter);
    });
  }

  Widget _actionButton(BuildContext context, VotersModel voter) {
    final delegation = ElectoralProfileController.instance;
    if (voter.nominatedBy == null) {
      return MyElevatedButton(
        lable: 'nominate'.tr,
        iconData: Icons.verified_outlined,
        onPressed: disableNominated()
            ? null
            : () {
                showDialog(
                  context: context,
                  builder: (_) {
                    return ConfirmRequest(
                      title: 'nominate'.tr,
                      content: withDelegatedSummary(
                        DelegatedAction.nominate,
                        'do_you_want_nominated_this_candidate'.tr,
                      ),
                      onPressed: () async {
                        try {
                          Map<String, dynamic> fieldToUpdate = {
                            "_id": voter.id,
                            // Direct: unchanged. Delegated: the principal.
                            "nominatedBy": _actingId,
                            "vCandidateStatus": CandidateStatus.nominated,
                            ...delegation.delegationFields,
                          };
                          await VoterController.instance.updateVotersApi(
                            fieldToUpdate: fieldToUpdate,
                          );
                        } catch (e) {
                          debugPrint(e.toString());
                        }
                      },
                    );
                  },
                );
              },
      );
    } else if (voter.secondedBy == null) {
      return MyElevatedButton(
        iconData: Icons.verified_rounded,
        onPressed: disableSeconded()
            ? null
            : () {
                showDialog(
                  context: context,
                  builder: (_) {
                    return ConfirmRequest(
                      title: 'second'.tr,
                      content: withDelegatedSummary(
                        DelegatedAction.endorse,
                        'do_you_want_second_this_candidate'.tr,
                      ),
                      onPressed: () async {
                        Map<String, dynamic> fieldToUpdate = {
                          "_id": voter.id,
                          "secondedBy": _actingId,
                          "vCandidateStatus": CandidateStatus.seconded,
                          ...delegation.delegationFields,
                        };
                        await VoterController.instance.updateVotersApi(
                          fieldToUpdate: fieldToUpdate,
                        );
                      },
                    );
                  },
                );
              },
        lable: 'second'.tr,
      );
    } else {
      return SizedBox.shrink();
    }
  }
}
