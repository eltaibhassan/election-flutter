import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/home/stages/stages/08_publication_results_objections/voter_tile.dart';
import 'package:election/screens/home/stages/stages/widget/emptyscreeen.dart';
import 'package:election/screens/home/stages/stages/widget/stage_header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/widget/final_results_effects.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PublicationFinalResults extends StatefulWidget {
  const PublicationFinalResults({super.key});

  @override
  State<PublicationFinalResults> createState() =>
      _PublicationFinalResultsState();
}

class _PublicationFinalResultsState extends State<PublicationFinalResults> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VoitingController.instance.getVoting();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Obx(() {
      final controller = VoitingController.instance;
      final response = controller.results;
      return FinalResultsEffects(
        stageName: response?.meta.stageName ?? Stages.publicationFinalResults,
        ready:
            controller.errorKey.value == null &&
            (response?.data.isNotEmpty ?? false),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
          child: Column(
            children: [
              HeaderSection(
                title: "publication_final_results".tr,
                subtitle: "final_results_subtitle".tr,
                isDark: isDark,
                cs: cs,
              ),
              const SizedBox(height: 14),
              Expanded(child: _buildVotersList(context)),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildVotersList(BuildContext context) {
    return Obx(() {
      final results = VoitingController.instance.results?.data ?? [];
      if (VoitingController.instance.errorKey.value != null) {
        return ApiFailure(
          message: VoitingController.instance.errorKey.value!,
          onRetry: VoitingController.instance.getVoting,
        );
      }
      return VoitingController.instance.isLoading && results.isEmpty
          ? const LoadingList()
          : RefreshIndicator(
              onRefresh: VoterController.instance.refreshApp,
              child: results.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(24),
                      children: [
                        const SizedBox(height: 40),
                        EmptyState(cs: Theme.of(context).colorScheme),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        return ResultTile(result: results[i], listIndex: i);
                      },
                    ),
            );
    });
  }
}
