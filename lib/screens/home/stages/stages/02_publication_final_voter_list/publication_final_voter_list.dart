import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/home/stages/stages/01_voter_list_display_objections/voter_tile.dart';
import 'package:election/screens/home/stages/stages/widget/emptyscreeen.dart';
import 'package:election/screens/home/stages/stages/widget/stage_header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PublicationFinalVoterList extends StatelessWidget {
  const PublicationFinalVoterList({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HeaderSection(
            title: "publication_final_voter_list".tr,
            subtitle: "كشف بقائمة الناخبين النهائية",
            showAppeal: false,
            isDark: isDark,
            cs: cs,
          ),
          const SizedBox(height: 14),
          Expanded(child: _buildVotersList(context)),
        ],
      ),
    );
  }

  Widget _buildVotersList(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Obx(() {
      final controller = VoterController.instance;
      final voters = controller.voters?.data ?? [];

      if (controller.isLoading) {
        return const Padding(padding: EdgeInsets.all(12), child: LoadingList());
      }

      if (controller.errorKey.value != null) {
        return ApiFailure(
          message: controller.errorKey.value!,
          onRetry: controller.refreshApp,
        );
      }

      return RefreshIndicator(
        onRefresh: controller.refreshApp,
        child: voters.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 40),
                  EmptyState(cs: cs),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                // padding: const EdgeInsets.all(12),
                itemCount: voters.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final voter = voters[index];
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: VotersListTile(
                      voter: voter,
                      listIndex: index,
                      subtitle: "ضمن قائمة الناخبين النهائية".tr,
                    ),
                  );
                },
              ),
      );
    });
  }
}
