import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class ApiFailure extends StatelessWidget {
  const ApiFailure({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message.tr, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: onRetry, child: Text('retry'.tr)),
        ],
      ),
    ),
  );
}
