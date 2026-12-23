import 'dart:async';

import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/delegation.dart';
import 'package:get/get.dart';

/// Every attendance-required electoral action a delegation can be used for.
/// Used for labels only: the active profile is NOT scoped to an action.
enum DelegatedAction { vote, nominate, endorse, appeal, confirm, withdraw }

/// What happened to a request to switch profile.
enum ProfileSwitchOutcome { noop, busy, needsConfirmation, switched }

/// A screen's unsent input / in-flight work, registered with the switcher.
///  * [dirty] unsent selections or form input: switching needs confirmation
///    and then runs [discard] (input is dropped, never moved to another profile);
///  * [busy] a submission is in flight: switching is refused until it ends.
class ProfileGuard {
  const ProfileGuard({
    required this.dirty,
    required this.busy,
    required this.discard,
  });
  final bool Function() dirty;
  final bool Function() busy;
  final void Function() discard;
}

/// One electoral profile: the voter's own, or a principal they may represent
/// through an APPROVED delegation. A profile is a participation context, not an
/// identity: the session and token always belong to the signed-in voter.
class ElectoralProfile {
  const ElectoralProfile({
    required this.id,
    required this.voterId,
    required this.fullName,
    required this.photoUrl,
    this.delegation,
  });

  /// `self` or the delegation id.
  final String id;
  final String voterId;
  final String fullName;
  final String photoUrl;
  final AssignedDelegation? delegation;

  bool get isSelf => delegation == null;
  bool get available => isSelf || delegation!.usable;
  String? get unavailableKey =>
      available ? null : delegation!.availability.explanationKey;
  bool get voted => delegation?.principalVoted ?? false;
}

const selfProfileId = 'self';

/// The ONE active electoral profile (replaces the per-screen participation
/// selectors).
///
///  * default after login: the voter's own profile;
///  * kept while navigating between stages, scoped to the signed-in voter and
///    the active election, cleared on logout, account switch and election change;
///  * a profile that becomes unavailable (principal present, delegation revoked,
///    feature off...) stays selected but BLOCKED: nothing is sent, the reason is
///    shown, and the voter must explicitly return to their own profile or pick
///    another one. It is never replaced silently;
///  * profile-specific data (availability, voting status) is re-fetched when a
///    delegated profile is chosen, and its actions stay disabled until that
///    answer arrives; a late answer for an older choice is ignored.
///
/// The backend remains the only authority: every delegated request carries the
/// delegation id and is re-authorized there.
class ElectoralProfileController extends GetxController {
  static ElectoralProfileController get instance => Get.find();

  /// Id of the approved delegation the voter acts under; null = own profile.
  final selectedDelegationId = RxnString();
  final loading = false.obs;
  final loadFailed = false.obs;

  int _generation = 0;
  final Map<Object, ProfileGuard> _guards = {};

  @override
  void onInit() {
    super.onInit();
    // The ballot draft and the voter-list writes (nominate, endorse, confirm,
    // withdraw, vote) belong to the profile that started them.
    registerGuard(
      this,
      ProfileGuard(
        dirty: () =>
            Get.isRegistered<VoterController>() &&
            VoterController.instance.selectedVoters.isNotEmpty,
        busy: () =>
            Get.isRegistered<VoterController>() &&
            VoterController.instance.isUpdating.value,
        discard: () {
          if (Get.isRegistered<VoterController>()) {
            VoterController.instance.clearSelection();
          }
        },
      ),
    );
  }

  // ---- guards ------------------------------------------------------------

  void registerGuard(Object owner, ProfileGuard guard) =>
      _guards[owner] = guard;
  void unregisterGuard(Object owner) => _guards.remove(owner);

  bool get switchLocked => _guards.values.any((g) => g.busy());
  bool get hasUnsentInput => _guards.values.any((g) => g.dirty());

  // ---- profiles ----------------------------------------------------------

  DelegationController get _delegations => DelegationController.instance;

  List<AssignedDelegation> get _assigned => _delegations.assigned;

  /// The own profile followed by one profile per approved delegation.
  List<ElectoralProfile> get profiles {
    final me = UserController.instance.userInfo.value;
    return [
      ElectoralProfile(
        id: selfProfileId,
        voterId: me?.id ?? '',
        fullName: me?.fullName ?? '',
        photoUrl: me?.photoURL ?? '',
      ),
      for (final d in _assigned)
        ElectoralProfile(
          id: d.id,
          voterId: d.principalId,
          fullName: d.principalName,
          photoUrl: d.principalPhotoUrl,
          delegation: d,
        ),
    ];
  }

  /// More than one profile: only then are switching controls shown.
  bool get hasDelegatedProfiles => _assigned.isNotEmpty;

  bool get isDelegated => selectedDelegationId.value != null;

  AssignedDelegation? get selectedDelegation {
    final id = selectedDelegationId.value;
    if (id == null) return null;
    for (final d in _assigned) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// The active profile's display name (the represented voter when delegated).
  String get activeName =>
      selectedDelegation?.principalName ??
      UserController.instance.userInfo.value?.fullName ??
      '';
  String get activePhotoUrl =>
      selectedDelegation?.principalPhotoUrl ??
      UserController.instance.userInfo.value?.photoURL ??
      '';

  /// Whose electoral entitlement is exercised: the principal of the active
  /// delegation, otherwise the signed-in voter ([self]). Null while a chosen
  /// delegation has vanished (nothing may then be attributed to anybody).
  String? representedId(String? self) =>
      selectedDelegation?.principalId ??
      (selectedDelegationId.value == null ? self : null);

  /// Identity of the active profile's data (cache/key scope).
  String get profileKey => selectedDelegationId.value ?? selfProfileId;

  /// Why the active profile cannot be used right now (null for the own
  /// profile and for a usable delegated one). A vanished delegation is reported.
  String? get blockedReasonKey {
    if (selectedDelegationId.value == null) return null;
    if (loadFailed.value) return 'electoral_profile_load_failed';
    final d = selectedDelegation;
    if (d == null) return 'delegation_unavailable_generic';
    return d.usable ? null : d.availability.explanationKey;
  }

  /// Actions are disabled: unusable, or its data is not authoritative yet.
  bool get blocked => blockedReasonKey != null || loading.value;

  /// The request fields that carry the delegation (empty for the own profile
  /// and whenever the active profile is blocked).
  Map<String, dynamic> get delegationFields {
    final d = selectedDelegation;
    return d != null && d.usable && !blocked
        ? {'delegationId': d.id}
        : const {};
  }

  /// The active represented voter's ballot was already cast (principal), or
  /// the signed-in voter's own (own profile).
  bool get activeVoted {
    final d = selectedDelegation;
    return d != null ? d.principalVoted : false;
  }

  // ---- switching ---------------------------------------------------------

  /// Requests a switch. Never silently drops input: unsent input yields
  /// [ProfileSwitchOutcome.needsConfirmation] and the caller asks the voter,
  /// then calls [confirmSwitch].
  ProfileSwitchOutcome select(String? delegationId) {
    if (delegationId == selectedDelegationId.value) {
      return ProfileSwitchOutcome.noop;
    }
    if (switchLocked) return ProfileSwitchOutcome.busy;
    if (delegationId != null) {
      final target = _assigned.where((d) => d.id == delegationId);
      // Only a currently usable, approved delegation can be chosen.
      if (target.isEmpty || !target.first.usable) {
        return ProfileSwitchOutcome.noop;
      }
    }
    if (hasUnsentInput) return ProfileSwitchOutcome.needsConfirmation;
    _commit(delegationId);
    return ProfileSwitchOutcome.switched;
  }

  /// After the voter confirmed discarding unsent input.
  ProfileSwitchOutcome confirmSwitch(String? delegationId) {
    if (switchLocked) return ProfileSwitchOutcome.busy;
    for (final g in _guards.values) {
      if (g.dirty()) g.discard();
    }
    _commit(delegationId);
    return ProfileSwitchOutcome.switched;
  }

  /// Explicit return to the voter's own profile.
  ProfileSwitchOutcome returnToSelf() => select(null);

  void _commit(String? delegationId) {
    final generation = ++_generation;
    selectedDelegationId.value = delegationId;
    if (Get.isRegistered<VoterController>() &&
        (VoterController.instance.voters != null ||
            VoterController.instance.isRefreshing)) {
      VoterController.instance.invalidateStageData();
      unawaited(VoterController.instance.getVoters());
    }
    loadFailed.value = false;
    if (delegationId == null) {
      loading.value = false;
      return;
    }
    unawaited(_load(generation, switching: true));
  }

  /// Re-fetches the profile-specific data. A late answer for an older choice
  /// never settles (or fails) the newer one.
  Future<void> _load(int generation, {bool switching = false}) async {
    loading.value = switching || _delegations.data.value == null;
    final ok = await _delegations.refreshNow();
    if (generation != _generation) return;
    loading.value = false;
    loadFailed.value = !ok;
  }

  Future<void> retry() => _load(++_generation);

  /// Logout, account switch, election change: nothing carries over.
  void resetSession() {
    _generation++;
    selectedDelegationId.value = null;
    loading.value = false;
    loadFailed.value = false;
  }
}
