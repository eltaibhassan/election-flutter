import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/result.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:election/utils/widget/final_results_effects.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:election/controllers/theme_setting_controller.dart';

class ResultTile extends StatelessWidget {
  final ResultModel result;
  final int listIndex;

  const ResultTile({super.key, required this.result, required this.listIndex});

  bool get _isLight => ThemeSettingController.instance.isLightTheme;

  @override
  Widget build(BuildContext context) {
    // final size = MediaQuery.of(context).size;
    // final theme = Theme.of(context);
    // final secondaryColor = theme.textTheme.bodySmall?.color?.withValues(
    //   alpha: 0.72,
    // );

    final bg = _isLight
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFF), Color(0xFFEFF5FF)],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF101318), Color(0xFF161B22)],
          );

    return Container(
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: BorderRadius.circular(myRadius),
        border: Border.all(
          color: _isLight ? const Color(0xFFE3E8EF) : const Color(0xFF232B36),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _isLight ? const Color(0x1A000000) : const Color(0x66000000),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      // padding: const EdgeInsets.all(7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Hero(
            tag: voterAvatarHeroTag(
              result.id.trim().isNotEmpty ? result.id : result.candidateId,
              listIndex,
            ),
            child: cachedHightWidthNetworkImage(
              mediaUrl: result.photoURL,
              width: 80,
              height: 80,
              radiusR: myRadius,
            ),
          ),

          const SizedBox(width: 12),
          if (result.rank > 0) ...[
            FinalResultRankGlow(
              rank: result.rank,
              child: _RankBadge(rank: result.rank, isLight: _isLight),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800, height: 1.2),
                ),
                SizedBox(height: 8),
                _buildProgress(context, result),
              ],
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildProgress(BuildContext context, ResultModel result) {
    final theme = Theme.of(context);
    // The server hides tallies unless the election publishes them; showing
    // "0 votes / 0%" would be misleading.
    if (!result.voteCountsVisible) {
      return Text(
        'vote_counts_hidden'.tr,
        style: theme.textTheme.bodySmall?.copyWith(
          color: _isLight ? const Color(0xFF6B7280) : const Color(0xFFAAB4C3),
        ),
      );
    }
    // Total from the paginated voters endpoint (meta.total), not the length
    // of the first loaded page.
    final totalVoters = VoterController.instance.voters?.meta.total ?? 0;

    final double progress = resultShare(result.votes, totalVoters);

    final int percent = (progress * 100).round();

    final Color trackColor = _isLight
        ? const Color(0xFFE8EDF5)
        : const Color(0xFF222A33);

    final Color fillColor = _isLight
        ? const Color(0xFF2E6BFF)
        : const Color(0xFF6EA8FF);

    Widget progressFill(double value) => FractionallySizedBox(
      widthFactor: value,
      child: Container(
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );

    final Color textSubColor = _isLight
        ? const Color(0xFF6B7280)
        : const Color(0xFFAAB4C3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: '${result.votes} ${'vote_unit'.tr} ',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: '${'out_of'.tr} $totalVoters ${'voter_unit'.tr}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            // Text(
            //   '${result.votes} صوت من أصل $totalVoters ناخب',
            //   style: theme.textTheme.bodyMedium?.copyWith(
            //     fontWeight: FontWeight.w700,
            //   ),
            // ),
            const Spacer(),
            Text(
              '$percent%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: textSubColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 10,
            width: double.infinity,
            color: trackColor,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FinalResultsEffects.animationOf(context) == null
                  ? progressFill(progress)
                  : TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) => progressFill(value),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 3),
      ],
    );
  }
}

/// Server-computed competition rank (ties share a number). Purely
/// informational: it does not declare winners.
class _RankBadge extends StatelessWidget {
  final int rank;
  final bool isLight;
  const _RankBadge({required this.rank, required this.isLight});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${'rank'.tr} $rank',
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isLight ? const Color(0xFFE8EDF5) : const Color(0xFF222A33),
        ),
        child: Text(
          '$rank',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}
