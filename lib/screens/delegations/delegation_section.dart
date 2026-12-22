import 'package:election/controllers/delegation_controller.dart';
import 'package:election/models/delegation.dart';
import 'package:election/screens/delegations/delegation_sheet.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// The "Delegate a Voter" button. The caller decides whether it may be shown
/// from the server snapshot (`DelegationController.canRequest`); the API
/// enforces the same rules independently.
class DelegateVoterButton extends StatelessWidget {
  const DelegateVoterButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ElevatedButton.icon(
        key: const Key('delegate-voter-button'),
        onPressed: () => showDelegationSheet(context),
        icon: const Icon(Icons.how_to_reg_rounded),
        label: Text('delegate_a_voter'.tr),
      ),
    );
  }
}

Color delegationStatusColor(DelegationStatus status, ColorScheme c) {
  switch (status) {
    case DelegationStatus.approved:
      return Colors.green;
    case DelegationStatus.pending:
      return Colors.orange;
    case DelegationStatus.rejected:
    case DelegationStatus.revoked:
      return c.error;
    case DelegationStatus.cancelled:
      return c.outline;
  }
}

/// The voter's own request (status, proxy, reason, actions by status) and the
/// delegations assigned to them as proxy. Renders nothing when there is none.
class DelegationsSection extends StatelessWidget {
  const DelegationsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = DelegationController.instance;
    return Obx(() {
      final data = controller.data.value;
      if (data == null) return const SizedBox.shrink();
      final latest = data.latest;
      if (latest == null && data.asProxy.isEmpty) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (latest != null)
              _MyRequestCard(
                item: latest,
                canRequestNew: controller.canRequest,
              ),
            if (data.asProxy.isNotEmpty)
              _AssignedCard(
                items: data.asProxy,
                usable: controller.proxyCanActNow,
              ),
          ],
        ),
      );
    });
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);
  final DelegationStatus status;

  @override
  Widget build(BuildContext context) {
    final color = delegationStatusColor(status, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'delegation_status_${status.name}'.tr,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _MyRequestCard extends StatelessWidget {
  const _MyRequestCard({required this.item, required this.canRequestNew});
  final MyDelegation item;
  final bool canRequestNew;

  Future<void> _cancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('delegation_cancel_request'.tr),
        content: Text('delegation_cancel_confirm'.tr),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            key: const Key('delegation-confirm-cancel'),
            onPressed: () => Get.back(result: true),
            child: Text('delegation_cancel_request'.tr),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await DelegationController.instance.cancelPending(item.id);
    if (error != null) buildSnackError(desc: error.tr);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'delegation_my_request'.tr,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              _StatusChip(item.status),
            ],
          ),
          if (item.proxy != null) ...[
            const SizedBox(height: 8),
            Text('${'delegation_proxy'.tr}: ${item.proxy!.fullName}'),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(item.proxy!.phone, style: theme.textTheme.bodySmall),
            ),
          ],
          const SizedBox(height: 8),
          Text(_note(item.status), style: theme.textTheme.bodySmall),
          if (item.status == DelegationStatus.rejected &&
              item.rejectionReason.isNotEmpty)
            _reason(c, 'delegation_rejection_reason'.tr, item.rejectionReason),
          if (item.status == DelegationStatus.revoked &&
              item.revocationReason.isNotEmpty)
            _reason(
              c,
              'delegation_revocation_reason'.tr,
              item.revocationReason,
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (item.isPending) ...[
                OutlinedButton(
                  key: const Key('delegation-edit'),
                  onPressed: () => showDelegationSheet(context, editing: item),
                  child: Text('delegation_edit_request'.tr),
                ),
                OutlinedButton(
                  key: const Key('delegation-cancel-request'),
                  onPressed: () => _cancel(context),
                  child: Text('delegation_cancel_request'.tr),
                ),
              ],
              if ((item.status == DelegationStatus.rejected ||
                      item.status == DelegationStatus.cancelled) &&
                  canRequestNew)
                ElevatedButton(
                  key: const Key('delegation-new-request'),
                  onPressed: () => showDelegationSheet(context),
                  child: Text('delegation_new_request'.tr),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reason(ColorScheme c, String label, String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text('$label: $text', style: TextStyle(color: c.error)),
  );

  String _note(DelegationStatus s) => switch (s) {
    DelegationStatus.pending => 'delegation_pending_note'.tr,
    DelegationStatus.approved => 'delegation_approved_note'.tr,
    DelegationStatus.rejected => 'delegation_rejected_note'.tr,
    DelegationStatus.cancelled => 'delegation_cancelled_note'.tr,
    DelegationStatus.revoked => 'delegation_revoked_note'.tr,
  };
}

class _AssignedCard extends StatelessWidget {
  const _AssignedCard({required this.items, required this.usable});
  final List<AssignedDelegation> items;
  final bool usable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'delegation_assigned_to_me'.tr,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final d in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.person_outline,
                        size: 18,
                        color: myPrimary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(d.principalName)),
                    ],
                  ),
                  // Approved but not usable right now (principal present,
                  // proxy absent...): say why, never present it as usable.
                  if (!d.usable)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 24),
                      child: Text(
                        d.availability.explanationKey.tr,
                        key: Key('assigned-reason-${d.id}'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            usable
                ? 'delegation_proxy_can_act'.tr
                : 'delegation_proxy_absent_note'.tr,
            key: const Key('delegation-proxy-note'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: usable ? Colors.green : c.error,
            ),
          ),
        ],
      ),
    );
  }
}

/// The voter is a principal with an APPROVED delegation but is marked present:
/// the delegation is paused (the principal has priority) and becomes usable
/// again if they are marked absent. Shown above the stage content.
class DelegationPausedNotice extends StatelessWidget {
  const DelegationPausedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = DelegationController.instance;
    return Obx(() {
      final latest = controller.latest;
      final paused =
          latest != null &&
          latest.status == DelegationStatus.approved &&
          (latest.availability?.principalPresent ?? false);
      if (!paused) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
        child: Material(
          key: const Key('delegation-paused'),
          color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                const Icon(Icons.pause_circle_outline, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text('delegation_paused_for_me'.tr)),
              ],
            ),
          ),
        ),
      );
    });
  }
}
