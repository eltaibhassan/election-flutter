import 'package:election/utils/widget/api_failure.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/home/stages/stages/08_publication_results_objections/voter_tile.dart';
import 'package:election/screens/home/stages/stages/widget/emptyscreeen.dart';
import 'package:election/screens/home/stages/stages/widget/stage_header.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PublicationResultsObjections extends StatefulWidget {
  const PublicationResultsObjections({super.key});

  @override
  State<PublicationResultsObjections> createState() =>
      _PublicationResultsObjectionsState();
}

class _PublicationResultsObjectionsState
    extends State<PublicationResultsObjections> {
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
      child: Column(
        children: [
          HeaderSection(
            title: "publication_results_objections".tr,
            subtitle: "preliminary_results_subtitle".tr,
            showAppeal: true,
            appealType: AppealType.result,
            appealTitle: "appeal_result".tr,
            appealFiledAgainst: null,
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
      // final controller = VoterController.instance;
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
              onRefresh: () async {
                await VoterController.instance.refreshApp();
              },
              child: results.isEmpty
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
                      itemCount: results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final result = results[index];
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          child: ResultTile(result: result, listIndex: index),
                        );
                      },
                    ),
            );
    });
  }
}
