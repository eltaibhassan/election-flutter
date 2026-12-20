import 'package:election/models/voters.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/widget/header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/remote_file.dart';
import 'package:election/api.dart';
import 'package:election/utils/widget/cach_network.dart';

class CandidateDetailsScreen extends StatelessWidget {
  final VotersModel voter;

  const CandidateDetailsScreen({super.key, required this.voter});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final size = MediaQuery.of(context).size;

    final hasImage = (voter.photoURL).trim().isNotEmpty;
    final hasBio = (voter.bio).trim().isNotEmpty;
    final hasCv = (voter.cv).trim().isNotEmpty;

    return Scaffold(
      appBar: MyAppHeader(title: 'candidate_details'.tr, width: size.width),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    myPrimary.withValues(alpha: .18),
                    myPrimary.withValues(alpha: .05),
                  ],
                ),
                border: Border.all(
                  color: c.outlineVariant.withValues(alpha: .35),
                ),
              ),
              child: Column(
                children: [
                  Hero(
                    tag: 'candidate-avatar-${voter.id}',
                    child: CircleAvatar(
                      radius: size.width * .16,
                      backgroundColor: c.surfaceContainerHighest,
                      child: hasImage
                          ? ClipOval(
                              child: cachedHightWidthNetworkImage(
                                mediaUrl: voter.photoURL,
                                width: size.width * .32,
                                height: size.width * .32,
                              ),
                            )
                          : Icon(
                              Icons.person_outline,
                              size: size.width * .12,
                              color: c.outline,
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    voter.fullName,
                    textAlign: TextAlign.center,
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'candidate_profile_information'.tr,
                    textAlign: TextAlign.center,
                    style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            _InfoCard(
              title: 'bio'.tr,
              icon: Icons.description_outlined,
              child: Text(
                hasBio ? voter.bio.trim() : 'no_bio_available'.tr,
                style: t.bodyMedium?.copyWith(height: 1.6),
              ),
            ),

            const SizedBox(height: 14),

            _InfoCard(
              title: 'curriculum_vitae'.tr,
              icon: Icons.picture_as_pdf_outlined,
              child: hasCv
                  ? SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _openCv(voter.cv),
                        icon: const Icon(Icons.open_in_new),
                        label: Text('open_cv'.tr),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    )
                  : Text(
                      'no_cv_uploaded'.tr,
                      style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCv(String url) async {
    try {
      await RemoteFile.open(url);
    } catch (e) {
      Api.showApiError(e);
    }
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _InfoCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.outlineVariant.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: c.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
