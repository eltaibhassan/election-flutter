import 'package:election/state/snapshot_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

/// Stable child slot: a refresh warning cannot dispose lists, forms or scroll state.
class RefreshNotice extends StatelessWidget {
  const RefreshNotice({super.key, required this.child, this.offline = false});
  final Widget child;
  final bool offline;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Obx(
        () => SnapshotRefresh.staleCount.value == 0 && !offline
            ? const SizedBox.shrink()
            : Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'refresh_stale'.tr,
                      semanticsLabel: 'refresh_stale'.tr,
                    ),
                  ),
                ),
              ),
      ),
      Expanded(child: child),
    ],
  );
}
