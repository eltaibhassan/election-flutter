import 'package:election/models/voters.dart';
import 'package:election/screens/home/stages/stages/widget/action_buttom.dart';
import 'package:election/screens/home/stages/stages/widget/modal_sheet.dart';
import 'package:election/screens/home/stages/stages/widget/candidate_details_screen.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class VotersListTile extends StatelessWidget {
  final VotersModel voter;
  final int listIndex;
  final bool isObjection;
  final String subtitle;

  const VotersListTile({
    super.key,
    required this.voter,
    required this.listIndex,
    this.isObjection = false,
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
            if (isObjection) _TrailingActions(voter: voter),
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
