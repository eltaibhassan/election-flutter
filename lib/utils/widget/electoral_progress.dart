import 'package:election/models/electoral_progress.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class ElectoralProgress extends StatelessWidget {
  final String label;
  final num? usedCount;
  final num? maxCount;
  final bool loading;
  final bool unavailable;

  const ElectoralProgress({
    super.key,
    required this.label,
    this.usedCount,
    this.maxCount,
    this.loading = false,
    this.unavailable = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final language = Get.locale?.languageCode ?? 'en';
    final progress = loading || unavailable
        ? null
        : ElectoralProgressValue.fromCounts(usedCount, maxCount);
    final count = progress == null
        ? (loading
                  ? 'electoral_progress_loading'
                  : 'electoral_progress_unavailable')
              .tr
        : 'electoral_progress_count'.trParams({
            'used': progressNumber(progress.used, language),
            'max': progressNumber(progress.max, language),
          });
    final color = progress?.complete == true
        ? (theme.brightness == Brightness.dark
              ? Colors.green.shade400
              : Colors.green.shade700)
        : theme.colorScheme.primary;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 250);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(label, style: theme.textTheme.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    count,
                    key: const Key('electoral-progress-count'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (progress != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress.fraction),
                duration: duration,
                curve: Curves.easeInOut,
                builder: (context, value, child) => LinearProgressIndicator(
                  value: value,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(4),
                  color: color,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  semanticsLabel: '$label: $count',
                  // Flutter's progress-bar semantics require a numeric value in 0..100.
                  // The localized action count belongs in the accessible label.
                  semanticsValue: '${(progress.fraction * 100).round()}',
                ),
              )
            else if (loading)
              LinearProgressIndicator(
                minHeight: 7,
                borderRadius: BorderRadius.circular(4),
                color: color,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                semanticsLabel: '$label: $count',
              )
            else
              Semantics(
                label: label,
                value: count,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
