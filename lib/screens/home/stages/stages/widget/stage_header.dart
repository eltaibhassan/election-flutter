import 'package:election/screens/home/stages/stages/widget/action_buttom.dart';
import 'package:election/screens/home/stages/stages/widget/modal_sheet.dart';
import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';

class HeaderSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool? showAppeal;
  final String? appealType;
  final String? appealTitle;
  final String? appealFiledAgainst;
  final bool isDark;
  final ColorScheme cs;
  final Widget? child;

  const HeaderSection({
    super.key,
    required this.title,
    required this.subtitle,
    this.showAppeal,
    this.appealType,
    this.appealTitle,
    this.appealFiledAgainst,
    required this.isDark,
    required this.cs,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  cs.surfaceContainerHighest.withValues(alpha: 0.90),
                  cs.surface.withValues(alpha: 0.96),
                ]
              : [myPrimary.withValues(alpha: 0.10), Colors.white],
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : myPrimary.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: myPrimary.withValues(alpha: 0.14),
                ),
                child: Icon(
                  Icons.how_to_vote_rounded,
                  color: myPrimary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color?.withValues(
                          alpha: 0.72,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (showAppeal != null && showAppeal == true)
                SquareActionButton(
                  icon: Icons.error_outline_rounded,
                  tooltip: 'اعتراض',
                  backgroundColor: Colors.red.withValues(alpha: 0.10),
                  iconColor: Colors.red.shade600,
                  onTap: () => showAppealBottomSheet(
                    context,
                    type: appealType ?? "",
                    title: appealTitle ?? "",
                    filedAgainst: appealFiledAgainst,
                  ),
                ),
              child ?? const SizedBox.shrink(),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}
