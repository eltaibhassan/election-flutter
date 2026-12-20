import 'package:material_ui/material_ui.dart';

class TitleAndStatus extends StatelessWidget {
  final String name;
  final String statusText;
  final Color statusColor;
  const TitleAndStatus({
    super.key,
    required this.name,
    required this.statusText,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: statusColor.withValues(alpha: 0.35)),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: Text(
              statusText,
              key: ValueKey(statusText),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: size.width * .04,
                fontWeight: FontWeight.w600,
                color: statusColor,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: size.width * .04,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

// class Chevron extends StatelessWidget {
//   final Color statusColor;
//   const Chevron({super.key, required this.statusColor});

//   @override
//   Widget build(BuildContext context) {
//     return Icon(
//       Icons.arrow_forward_ios_rounded,
//       size: 18,
//       color: statusColor.withValues(alpha: .9),
//     );
//   }
// }

// class StudentStatus {
//   final Color color;
//   final String text;
//   const StudentStatus({required this.color, required this.text});
// }
