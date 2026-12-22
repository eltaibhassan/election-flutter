import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/hero_tags.dart';
import 'package:material_ui/material_ui.dart';
import 'package:election/utils/widget/cach_network.dart';

class VotingTile extends StatelessWidget {
  final VotersModel voter;
  final bool isSelected;
  final int index;

  /// فهرس الصف في القائمة (0..n) لوسم [Hero] فريد
  final int listIndex;
  final VoidCallback? onTap;
  final ValueChanged<bool?>? onChanged;

  const VotingTile({
    super.key,
    required this.voter,
    required this.isSelected,
    required this.index,
    required this.listIndex,
    this.onTap,
    this.onChanged,
  });

  bool get _isLight => ThemeSettingController.instance.isLightTheme;

  /// The voter's own ballot is final once cast; while voting for a principal
  /// the tile stays usable (the server decides whether that right was used).
  bool get isDisabled =>
      ElectoralProfileController.instance.blocked ||
      (ElectoralProfileController.instance.isDelegated
          ? ElectoralProfileController.instance.activeVoted
          : UserController.instance.userInfo.value?.voteStatus ==
                VoteStatus.voted);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor = isDisabled
        ? (_isLight ? const Color(0xFFF3F4F6) : const Color(0xFF101418))
        : (_isLight ? const Color(0xFFFDFDFD) : const Color(0xFF14181F));

    final borderColor = isDisabled
        ? (_isLight ? const Color(0xFFE5E7EB) : const Color(0xFF222A33))
        : isSelected
        ? myPrimary
        : (_isLight ? const Color(0xFFE6EAF0) : const Color(0xFF28303A));

    final shadowColor = isDisabled
        ? Colors.transparent
        : (_isLight ? const Color(0x14000000) : const Color(0x33000000));

    return Opacity(
      opacity: isDisabled ? 0.65 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        // margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: borderColor,
            width: isSelected && !isDisabled ? 1.6 : 1,
          ),
          boxShadow: isDisabled
              ? []
              : [
                  BoxShadow(
                    color: shadowColor,
                    blurRadius: isSelected ? 18 : 10,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: isDisabled
                ? null
                : (onTap ?? () => onChanged?.call(!isSelected)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
              child: Row(
                children: [
                  // _buildIndexBadge(),
                  // const SizedBox(width: 12),
                  // VoterAvatar(imageUrl: voter.photo, size: 58),
                  Hero(
                    tag: voterAvatarHeroTag(voter.id, listIndex),
                    child: cachedHightWidthNetworkImage(
                      mediaUrl: voter.photoURL,
                      width: 80,
                      height: 80,
                      radiusR: myRadius,
                    ),
                  ),
                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          voter.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: isDisabled
                                ? (_isLight
                                      ? const Color(0xFF9CA3AF)
                                      : const Color(0xFF7B8794))
                                : null,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          voter.bio,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isDisabled
                                ? (_isLight
                                      ? const Color(0xFF9CA3AF)
                                      : const Color(0xFF7B8794))
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),
                  _buildCheckbox(context),
                  const SizedBox(width: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCheckbox(BuildContext context) {
    final active = isDisabled ? const Color(0xFF9CA3AF) : myPrimary;
    final border = _isLight ? const Color(0xFFD1D7E0) : const Color(0xFF3A4656);
    final iconColor = Colors.white;

    return GestureDetector(
      onTap: isDisabled ? null : () => onChanged?.call(!isSelected),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: isDisabled
              ? Colors.transparent
              : (isSelected ? active : Colors.transparent),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: isDisabled
                ? (_isLight ? const Color(0xFFE5E7EB) : const Color(0xFF2A3440))
                : (isSelected ? active : border),
            width: 1.6,
          ),
        ),
        child: isDisabled
            ? Icon(
                Icons.block_rounded,
                size: 16,
                color: _isLight
                    ? const Color(0xFF9CA3AF)
                    : const Color(0xFF7B8794),
              )
            : isSelected
            ? Icon(Icons.check_rounded, size: 18, color: iconColor)
            : null,
      ),
    );
  }
}
