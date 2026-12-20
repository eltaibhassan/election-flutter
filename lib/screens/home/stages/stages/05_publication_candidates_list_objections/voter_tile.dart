import 'package:election/models/voters.dart';
import 'package:election/screens/home/stages/stages/widget/action_buttom.dart';
import 'package:election/screens/home/stages/stages/widget/candidate_details_screen.dart';
import 'package:election/screens/home/stages/stages/widget/modal_sheet.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:material_ui/material_ui.dart';
import 'package:election/utils/constants/sizes.dart';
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
            Expanded(
              child: _ContentSection(voter: voter, subtitle: voter.bio),
            ),
            const SizedBox(width: 10),
            _TrailingActions(voter: voter),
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
    final secondaryColor = theme.textTheme.bodySmall?.color?.withValues(
      alpha: 0.72,
    );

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
        SizedBox(height: 5),
        Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: secondaryColor,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _TrailingActions extends StatelessWidget {
  final VotersModel voter;

  const _TrailingActions({required this.voter});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SquareActionButton(
            icon: Icons.visibility_outlined,
            tooltip: 'التفاصيل',
            backgroundColor: isLight
                ? myPrimary.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.06),
            iconColor: myPrimary,
            onTap: () => Get.to(() => CandidateDetailsScreen(voter: voter)),
          ),
          const SizedBox(height: 5),
          SquareActionButton(
            icon: Icons.error_outline_rounded,
            tooltip: 'اعتراض',
            backgroundColor: Colors.red.withValues(alpha: 0.10),
            iconColor: Colors.red.shade600,
            onTap: () => showAppealBottomSheet(
              context,
              type: AppealType.member,
              title: "appeal_member".tr,
              filedAgainst: voter.id,
            ),
          ),
        ],
      ),
    );
  }
}

// class _ContentSection extends StatelessWidget {
//   final VotersModel voter;
//   const _ContentSection({required this.voter});

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);

//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         const SizedBox(height: 5),
//         Text(
//           voter.fullName,
//           maxLines: 2,
//           overflow: TextOverflow.ellipsis,
//           style: theme.textTheme.titleMedium?.copyWith(
//             fontWeight: FontWeight.w800,
//             height: 1.2,
//           ),
//         ),
//         SizedBox(height: 3),
//         Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [_buildNominatedButton(context, voter)],
//         ),
//       ],
//     );
//   }
// }

// Widget _buildNominatedButton(BuildContext context, VotersModel voter) {
//   if (voter.vCandidateStatus == VCandidateStatus.confirmed) {
//     return MyElevatedButton(
//       vpadding: 2,
//       iconData: Icons.error_outline,
//       onPressed: () => showAppealBottomSheet(
//         context,
//         type: AppealType.candidate,
//         title: "appeal".tr,
//         filedAgainst: voter.id,
//       ),
//       lable: 'appeal'.tr,
//     );
//   }

//   return SizedBox.shrink();
// }

// //   @override
// //   Widget build(BuildContext context) {
// //     final size = MediaQuery.of(context).size;

// //     final bg = _isLight
// //         ? const LinearGradient(
// //             begin: Alignment.topLeft,
// //             end: Alignment.bottomRight,
// //             colors: [Color(0xFFF8FAFF), Color(0xFFEFF5FF)],
// //           )
// //         : const LinearGradient(
// //             begin: Alignment.topLeft,
// //             end: Alignment.bottomRight,
// //             colors: [Color(0xFF101318), Color(0xFF161B22)],
// //           );

// //     return AnimatedContainer(
// //       duration: const Duration(milliseconds: 200),
// //       curve: Curves.easeInOut,
// //       decoration: BoxDecoration(
// //         gradient: bg,
// //         borderRadius: BorderRadius.circular(myRadius),
// //         border: Border.all(
// //           color: _isLight ? const Color(0xFFE3E8EF) : const Color(0xFF232B36),
// //           width: 1,
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: _isLight ? const Color(0x1A000000) : const Color(0x66000000),
// //             blurRadius: 10,
// //             offset: const Offset(0, 6),
// //           ),
// //         ],
// //       ),
// //       padding: const EdgeInsets.all(7),
// //       child: Row(
// //         crossAxisAlignment: CrossAxisAlignment.center,
// //         children: [
// //           VoterAvatar(imageUrl: voter.photo, size: size.width * .16),
// //           const SizedBox(width: 12),
// //           Expanded(
// //             child: Column(
// //               crossAxisAlignment: CrossAxisAlignment.start,
// //               children: [
// //                 Text(
// //                   voter.fullName,
// //                   maxLines: 1,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: Theme.of(context).textTheme.headlineMedium?.copyWith(
// //                     fontSize: size.width * .05,
// //                     fontWeight: FontWeight.w500,
// //                     height: 1.1,
// //                   ),
// //                 ),
// //                 SizedBox(height: 8),
// //                 _buildNominatedButton(context, voter),
// //               ],
// //             ),
// //           ),
// //           const SizedBox(width: 8),
// //         ],
// //       ),
// //     );
// //   }
