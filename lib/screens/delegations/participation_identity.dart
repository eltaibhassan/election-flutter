import 'package:election/controllers/delegation_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Translation key of the action-specific "on behalf of" label.
String delegatedActionLabelKey(DelegatedAction action) => switch (action) {
  DelegatedAction.vote => 'vote_on_behalf_of',
  DelegatedAction.nominate => 'nominate_on_behalf_of',
  DelegatedAction.endorse => 'endorse_on_behalf_of',
  DelegatedAction.appeal => 'appeal_on_behalf_of',
  DelegatedAction.confirm => 'confirm_on_behalf_of',
  DelegatedAction.withdraw => 'withdraw_on_behalf_of',
};

/// Translation key of the bare action name used in the confirmation line.
String delegatedActionNameKey(DelegatedAction action) =>
    'delegation_action_${action.name}';

/// "ACTION — on behalf of NAME" for the current delegated choice, or an
/// empty string for "myself". Used by every final confirmation so the voter
/// always sees WHAT is done and FOR WHOM.
String delegatedSummary(DelegatedAction action) {
  final d = DelegationController.instance.selectedDelegation;
  if (d == null) return '';
  return 'delegation_action_for'.trParams({
    'action': delegatedActionNameKey(action).tr,
    'name': d.principalName,
  });
}

/// Dialog text with the delegated summary in front (unchanged for "myself").
String withDelegatedSummary(DelegatedAction action, String content) {
  final summary = delegatedSummary(action);
  return summary.isEmpty ? content : '$summary\n\n$content';
}

/// Participation identity for an attendance-required action: the voter's own
/// right, or the right of a principal who delegated to them.
///
/// * The represented voter's name is always shown.
/// * Approved delegations that cannot be used right now (principal present,
///   proxy absent...) are listed, disabled, with the reason; they are never
///   executable.
/// * A delegation that vanished or became unusable is reported; it is never
///   swapped for "myself" behind the voter's back.
/// * The choice belongs to [action]: it starts from "myself" when the action
///   screen opens and is cleared when it closes.
class ParticipationIdentitySelector extends StatefulWidget {
  final DelegatedAction action;

  /// Screens that host several actions (nominate AND endorse; confirm AND
  /// withdraw) show the generic "participate on behalf of" label; the final
  /// confirmation still names the exact action.
  final bool genericLabel;
  const ParticipationIdentitySelector({
    super.key,
    required this.action,
    this.genericLabel = false,
  });

  @override
  State<ParticipationIdentitySelector> createState() =>
      _ParticipationIdentitySelectorState();
}

class _ParticipationIdentitySelectorState
    extends State<ParticipationIdentitySelector> {
  late final DelegationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = DelegationController.instance;
    _controller.enterAction(widget.action);
  }

  @override
  void dispose() {
    _controller.leaveAction(widget.action);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Obx(() {
      final assigned = controller.offered;
      if (assigned.isEmpty) return const SizedBox.shrink();
      final selected = controller.selectedDelegationId.value;
      final lost = controller.selectionLost.value || controller.blocked;
      final theme = Theme.of(context);
      // A Material (not a coloured DecoratedBox) so the radio tiles can paint
      // their ink on the card.
      return Padding(
        key: const Key('vote-identity'),
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: theme.colorScheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('participate_as'.tr, style: theme.textTheme.titleSmall),
                RadioGroup<String?>(
                  groupValue: lost && selected != null ? '__lost__' : selected,
                  onChanged: (v) => controller.selectIdentity(v),
                  child: Column(
                    children: [
                      RadioListTile<String?>(
                        key: const Key('identity-self'),
                        dense: true,
                        value: null,
                        title: Text('participate_on_my_behalf'.tr),
                      ),
                      for (final d in assigned)
                        RadioListTile<String?>(
                          key: Key('identity-${d.id}'),
                          dense: true,
                          enabled: d.usable,
                          value: d.id,
                          title: Text(
                            (widget.genericLabel
                                    ? 'participate_on_behalf_of'
                                    : delegatedActionLabelKey(widget.action))
                                .trParams({'name': d.principalName}),
                          ),
                          subtitle: d.usable
                              ? null
                              : Text(
                                  d.availability.explanationKey.tr,
                                  key: Key('identity-reason-${d.id}'),
                                ),
                        ),
                    ],
                  ),
                ),
                if (lost && selected != null)
                  Text(
                    controller.blockedReasonKey?.tr ??
                        'delegation_not_usable'.tr,
                    key: const Key('identity-lost'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Shows "ACTION — on behalf of NAME" while a delegated identity is
/// chosen. Nothing for "myself".
class DelegatedActionBanner extends StatelessWidget {
  final DelegatedAction action;
  const DelegatedActionBanner({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final d = DelegationController.instance.selectedDelegation;
      if (d == null) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          key: const Key('delegated-banner'),
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                const Icon(Icons.how_to_reg_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(delegatedSummary(action))),
              ],
            ),
          ),
        ),
      );
    });
  }
}
