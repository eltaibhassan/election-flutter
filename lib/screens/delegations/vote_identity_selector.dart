import 'package:election/controllers/delegation_controller.dart';
import 'package:election/screens/delegations/participation_identity.dart';
import 'package:material_ui/material_ui.dart';

/// Voting keeps its historical name; every action uses the same selector.
class VoteIdentitySelector extends StatelessWidget {
  const VoteIdentitySelector({super.key});

  @override
  Widget build(BuildContext context) =>
      const ParticipationIdentitySelector(action: DelegatedAction.vote);
}
