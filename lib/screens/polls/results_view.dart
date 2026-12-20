import 'package:election/models/polls.dart';
import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';

class PollResultsView extends StatelessWidget {
  final PollModel poll;

  const PollResultsView({super.key, required this.poll});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Container(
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
                'نتائج الاستطلاع',
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                poll.title,
                style: t.titleMedium?.copyWith(color: c.onSurfaceVariant),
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
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...poll.results.map(
          (q) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _PollResultQuestionCard(question: q),
          ),
        ),
      ],
    );
  }
}

class _PollResultQuestionCard extends StatelessWidget {
  final PollResultQuestionModel question;

  const _PollResultQuestionCard({required this.question});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    final options = [...question.options]
      ..sort((a, b) => b.votes.compareTo(a.votes));

    return Container(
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
            question.questionText,
            style: t.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'إجمالي الأصوات: ${question.totalVotes}',
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          ...options.map(
            (option) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PollResultOptionTile(option: option),
            ),
          ),
        ],
      ),
    );
  }
}

class _PollResultOptionTile extends StatelessWidget {
  final PollResultOptionModel option;

  const _PollResultOptionTile({required this.option});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    final progress = (option.percentage / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                option.label,
                style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${option.votes} صوت • ${option.percentage.toStringAsFixed(1)}%',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 10,
            backgroundColor: c.surfaceContainerHighest,
            color: myPrimary,
          ),
        ),
      ],
    );
  }
}
