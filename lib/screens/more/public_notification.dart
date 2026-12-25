import 'package:election/utils/widget/header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

/// A general (public) notification opened from the system tray when the inbox
/// cannot show it: nobody is signed in, or it belongs to another election.
class PublicNotificationScreen extends StatelessWidget {
  const PublicNotificationScreen({
    super.key,
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: MyAppHeader(
        title: "التنبيهات".tr,
        width: MediaQuery.of(context).size.width,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            title,
            style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Text(body, style: theme.bodyMedium),
        ],
      ),
    );
  }
}
