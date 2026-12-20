import 'package:election/models/polls.dart';
import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';

class PollHeaderCard extends StatelessWidget {
  final PollModel poll;
  final int currentIndex;
  final int totalQuestions;
  final double progress;
  final int answeredCount;

  const PollHeaderCard({
    super.key,
    required this.poll,
    required this.currentIndex,
    required this.totalQuestions,
    required this.progress,
    required this.answeredCount,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            poll.title,
            style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          if ((poll.description ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              poll.description!.trim(),
              style: t.bodyMedium?.copyWith(
                color: c.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'السؤال ${currentIndex + 1} من $totalQuestions',
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                'تمت الإجابة على $answeredCount',
                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: myPrimary.withValues(alpha: 0.2),
              color: myPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
