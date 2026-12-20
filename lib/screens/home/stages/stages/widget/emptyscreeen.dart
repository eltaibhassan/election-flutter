import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';

class EmptyState extends StatelessWidget {
  final ColorScheme cs;

  const EmptyState({super.key, required this.cs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Column(
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: myPrimary.withValues(alpha: 0.10),
            ),
            child: Icon(
              Icons.people_outline_rounded,
              size: 42,
              color: myPrimary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'لا توجد بيانات حالياً',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'لم يتم العثور على مرشحين أو عناصر متاحة للعرض في هذه المرحلة',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.68),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : cs.surfaceContainerHighest.withValues(alpha: 0.45),
            ),
            child: Text(
              'قم بسحب القائمة للأسفل لإعادة التحديث',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
