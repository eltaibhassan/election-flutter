import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/home/stages/stages/widget/candidate_details_screen.dart';
import 'package:election/screens/home/stages/stages/widget/confirm_request.dart';
import 'package:election/utils/constants/candidate_status.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:material_ui/material_ui.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/screens/home/stages/stages/widget/name_status.dart';
import 'package:get/get.dart';

class VotersTile extends StatelessWidget {
  final VotersModel voter;
  final int listIndex;

  const VotersTile({super.key, required this.voter, required this.listIndex});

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
            Expanded(child: _ContentSection(voter: voter)),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}

class _ContentSection extends StatelessWidget {
  final VotersModel voter;
  const _ContentSection({required this.voter});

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
          children: [_buildNominatedButton(context, voter)],
        ),
      ],
    );
  }
}

Widget _buildNominatedButton(BuildContext context, VotersModel voter) {
  // While acting for a principal, the signed-in voter's OWN confirm/withdraw
  // buttons are hidden so the two identities can never be mixed up.
  final himself =
      UserController.instance.userInfo.value?.id == voter.id &&
      ElectoralProfileController.instance.selectedDelegationId.value == null;

  if (voter.vCandidateStatus == VCandidateStatus.confirmed) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TitleAndStatus(
        name: ' ',
        statusText: 'confirmed'.tr,
        statusColor: const Color.fromARGB(255, 51, 156, 53),
      ),
    );
  }
  if (voter.vCandidateStatus == VCandidateStatus.withdrawn) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TitleAndStatus(
        name: ' ',
        statusText: 'withdrawn'.tr,
        statusColor: Colors.red,
      ),
    );
  }
  if (!himself && voter.vCandidateStatus == VCandidateStatus.seconded) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TitleAndStatus(
        name: ' ',
        statusText:
            '${'nominated_by'.tr} ${'waiting_for_confirmation_or_withdrawal'.tr}',
        statusColor: const Color.fromARGB(255, 51, 156, 53),
      ),
    );
  }
  if (himself && voter.vCandidateStatus == VCandidateStatus.seconded) {
    return Row(
      children: [
        MyElevatedButton(
          vpadding: 2,
          iconData: Icons.verified_outlined,
          color: Colors.green,
          onPressed: () {
            showDialog(
              context: context,
              builder: (_) {
                return ConfirmRequest(
                  title: 'confirm'.tr,
                  content: 'do_you_want_confirm_this_candidate'.tr,
                  onPressed: () async {
                    await VoterController.instance.confirmCandidacy(
                      voterId: voter.id,
                    );
                  },
                );
              },
            );
          },
          lable: 'confirm'.tr,
        ),
        const SizedBox(width: 8),
        MyElevatedButton(
          vpadding: 2,
          iconData: Icons.verified_rounded,
          color: Colors.red,
          onPressed: () {
            showDialog(
              context: context,
              builder: (_) {
                return ConfirmRequest(
                  title: 'withdraw'.tr,
                  content: 'do_you_want_withdraw_this_candidate'.tr,
                  onPressed: () async {
                    Map<String, dynamic> fieldToUpdate = {
                      "_id": voter.id,
                      "vCandidateStatus": CandidateStatus.withdrawn,
                    };
                    await VoterController.instance.updateVotersApi(
                      fieldToUpdate: fieldToUpdate,
                    );
                  },
                );
              },
            );
          },
          lable: 'withdraw'.tr,
        ),
      ],
    );
  }
  return SizedBox.shrink();
}
