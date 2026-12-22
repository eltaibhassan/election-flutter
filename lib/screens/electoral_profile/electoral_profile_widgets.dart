import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Translation key of the bare action name used in the confirmation line.
String delegatedActionNameKey(DelegatedAction action) =>
    'delegation_action_${action.name}';

/// "ACTION — on behalf of NAME" for the active delegated profile, or an empty
/// string for the voter's own profile. Used by every final confirmation so the
/// voter always sees WHAT is done and FOR WHOM.
String delegatedSummary(DelegatedAction action) {
  final d = ElectoralProfileController.instance.selectedDelegation;
  if (d == null) return '';
  return 'delegation_action_for'.trParams({
    'action': delegatedActionNameKey(action).tr,
    'name': d.principalName,
  });
}

/// Dialog text with the delegated summary in front (unchanged for the own profile).
String withDelegatedSummary(DelegatedAction action, String content) {
  final summary = delegatedSummary(action);
  return summary.isEmpty ? content : '$summary\n\n$content';
}

/// Switches profile. Unsent input is never dropped silently: the voter is asked
/// first, and cancelling keeps the current profile and its input. A submission
/// in flight refuses the switch.
Future<void> switchElectoralProfile(
  BuildContext context,
  String? delegationId,
) async {
  final controller = ElectoralProfileController.instance;
  switch (controller.select(delegationId)) {
    case ProfileSwitchOutcome.busy:
      buildSnackError(desc: 'electoral_profile_busy'.tr);
    case ProfileSwitchOutcome.needsConfirmation:
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('electoral_profile_discard_title'.tr),
          content: Text('electoral_profile_discard_content'.tr),
          actions: [
            TextButton(
              key: const Key('profile-discard-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('cancel'.tr),
            ),
            TextButton(
              key: const Key('profile-discard-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text('electoral_profile_discard_confirm'.tr),
            ),
          ],
        ),
      );
      if (ok == true) {
        if (controller.confirmSwitch(delegationId) ==
            ProfileSwitchOutcome.busy) {
          buildSnackError(desc: 'electoral_profile_busy'.tr);
        }
      }
    case ProfileSwitchOutcome.noop:
    case ProfileSwitchOutcome.switched:
      break;
  }
}

/// "ACTION — on behalf of NAME" right above a final submit button while a
/// delegated profile is active. Nothing for the voter's own profile.
class DelegatedSummaryLine extends StatelessWidget {
  const DelegatedSummaryLine({super.key, required this.action});
  final DelegatedAction action;

  @override
  Widget build(BuildContext context) => Obx(() {
    ElectoralProfileController.instance.selectedDelegationId.value;
    final text = delegatedSummary(action);
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        key: const Key('delegated-summary-line'),
        color: Theme.of(context).colorScheme.primaryContainer
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              const Icon(Icons.how_to_reg_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  });
}

/// Header avatar: the ACTIVE profile's picture (with an icon badge while a
/// delegated profile is active: never colour alone). Shown only for voters with
/// at least one approved delegation; everybody else keeps the unchanged header.
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final profile = ElectoralProfileController.instance;
    return Obx(() {
      // Rebuild when delegations or the choice change.
      DelegationController.instance.data.value;
      profile.selectedDelegationId.value;
      if (!profile.hasDelegatedProfiles) return const SizedBox.shrink();
      final name = profile.activeName;
      return Semantics(
        button: true,
        label: 'electoral_profile_menu_title'.tr,
        child: Tooltip(
          message: 'electoral_profile_menu_title'.tr,
          child: InkResponse(
            key: const Key('profile-avatar-button'),
            radius: 28,
            onTap: () => showElectoralProfileSheet(context),
            child: SizedBox(
              width: size + 8,
              height: size + 8,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: _Avatar(
                      name: name,
                      url: profile.activePhotoUrl,
                      size: size,
                    ),
                  ),
                  if (profile.isDelegated)
                    PositionedDirectional(
                      end: -2,
                      bottom: -2,
                      child: Container(
                        key: const Key('delegated-avatar-badge'),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.how_to_reg_rounded,
                          size: 12,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url, required this.size});
  final String name;
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Photo when the principal has one, otherwise the initial (no network).
    if (url.trim().isNotEmpty) {
      return ClipOval(
        child: cachedHightWidthNetworkImage(
          mediaUrl: url,
          width: size,
          height: size,
          circle: true,
        ),
      );
    }
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Text(initial),
    );
  }
}

/// The profile menu: "My Profile" and one entry per approved delegation. The
/// selected profile carries a check icon AND a text/semantics label; unavailable
/// profiles stay visible, disabled, with the reason.
Future<void> showElectoralProfileSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) =>
        ElectoralProfileSheet(onClose: () => Navigator.of(sheetContext).pop()),
  );
}

class ElectoralProfileSheet extends StatelessWidget {
  const ElectoralProfileSheet({super.key, this.onClose});

  /// Closes the surface hosting the menu (the bottom sheet).
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final profile = ElectoralProfileController.instance;
    final theme = Theme.of(context);
    return SafeArea(
      child: Obx(() {
        final profiles = profile.profiles;
        final locked = profile.switchLocked;
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                'electoral_profile_menu_title'.tr,
                style: theme.textTheme.titleMedium,
              ),
            ),
            for (final p in profiles)
              _ProfileTile(
                profile: p,
                selected:
                    (p.isSelf && !profile.isDelegated) ||
                    (!p.isSelf && p.id == profile.selectedDelegationId.value),
                locked: locked,
                onTap: () async {
                  // Any confirmation is asked from the still-open sheet; it closes after.
                  await switchElectoralProfile(context, p.isSelf ? null : p.id);
                  onClose?.call();
                },
              ),
            const Divider(),
            ListTile(
              key: const Key('profile-manage-delegations'),
              leading: const Icon(Icons.groups_2_outlined),
              title: Text('electoral_profile_manage'.tr),
              onTap: () {
                onClose?.call();
                Get.to(() => const DelegationsManagementScreen());
              },
            ),
          ],
        );
      }),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.selected,
    required this.locked,
    required this.onTap,
  });
  final ElectoralProfile profile;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = profile.available && (!locked || selected);
    final label = profile.isSelf
        ? 'electoral_profile_mine'.tr
        : 'electoral_profile_delegated'.tr;
    return Semantics(
      selected: selected,
      enabled: enabled,
      child: ListTile(
        key: Key('profile-${profile.id}'),
        enabled: enabled,
        minTileHeight: 56,
        leading: SizedBox(
          width: 40,
          height: 40,
          child: _Avatar(
            name: profile.fullName,
            url: profile.photoUrl,
            size: 40,
          ),
        ),
        title: Text(
          profile.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            if (!profile.available)
              Text(
                profile.unavailableKey!.tr,
                key: Key('profile-reason-${profile.id}'),
              ),
          ],
        ),
        isThreeLine: !profile.available,
        trailing: selected
            ? Tooltip(
                message: 'electoral_profile_selected'.tr,
                child: Icon(
                  Icons.check_circle,
                  key: Key('profile-selected-${profile.id}'),
                  color: Theme.of(context).colorScheme.primary,
                  semanticLabel: 'electoral_profile_selected'.tr,
                ),
              )
            : null,
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

/// Slim, persistent indicator shown ONLY while a delegated profile is active:
/// who the voter participates for, whether it can act now, and the explicit way
/// back. It never switches profile by itself.
class ActiveProfileBanner extends StatelessWidget {
  const ActiveProfileBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = ElectoralProfileController.instance;
    return Obx(() {
      DelegationController.instance.data.value;
      if (!profile.isDelegated) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final reasonKey = profile.blockedReasonKey;
      final warn = reasonKey != null;
      final name = profile.activeName;
      return Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
        child: Semantics(
          liveRegion: true,
          child: Material(
            key: const Key('active-profile-banner'),
            color:
                (warn
                        ? theme.colorScheme.tertiaryContainer
                        : theme.colorScheme.primaryContainer)
                    .withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      profile.loading.value
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              warn
                                  ? Icons.warning_amber_rounded
                                  : Icons.how_to_reg_rounded,
                              size: 18,
                            ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty
                                  ? 'electoral_profile_delegated'.tr
                                  : 'electoral_profile_banner'.trParams({
                                      'name': name,
                                    }),
                              style: theme.textTheme.labelLarge,
                            ),
                            if (profile.loading.value)
                              Text('electoral_profile_loading'.tr),
                            if (warn && !profile.loading.value)
                              Text(
                                '${reasonKey.tr} ${'electoral_profile_blocked_hint'.tr}',
                                key: const Key('active-profile-reason'),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(
                      spacing: 4,
                      children: [
                        if (profile.loadFailed.value)
                          TextButton(
                            key: const Key('profile-retry'),
                            onPressed: profile.retry,
                            child: Text('electoral_profile_retry'.tr),
                          ),
                        TextButton(
                          key: const Key('profile-return'),
                          onPressed: () =>
                              switchElectoralProfile(context, null),
                          child: Text('electoral_profile_return'.tr),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// The existing delegation management UI (status of the voter's request,
/// delegations assigned to them) on its own screen.
class DelegationsManagementScreen extends StatelessWidget {
  const DelegationsManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('electoral_profile_manage'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(15),
        children: [
          const DelegationsSection(),
          if (DelegationController.instance.canRequest)
            const DelegateVoterButton(),
        ],
      ),
    );
  }
}
