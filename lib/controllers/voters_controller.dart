import 'package:election/state/snapshot_refresh.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:dio/dio.dart' show CancelToken;

// ignore_for_file: avoid_print
import 'dart:async';

import 'package:election/api.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/models/nomination_allowance.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

enum VoteSubmitOutcome { recorded, alreadyVoted, rejected, unknown, ignored }

class VoterController extends GetxController {
  static VoterController get instance => Get.find();

  var isInsertingMobile = false.obs;

  RxBool applaytoall = false.obs;

  final fetchState = SnapshotRefresh();
  RxBool get _isLoading => fetchState.loading;
  bool get isRefreshing => fetchState.refreshing.value;
  bool get isLoading => _isLoading.value; // ✅ يرجع bool عادي

  // final RxBool _isUpdating = false.obs;
  // bool get isUpdating => _isUpdating.value;

  var isUpdating = false.obs;
  final voteOutcomeUnknown = false.obs;
  final ballotReviewRequired = false.obs;

  /// استجابة كاملة: _voters.value?.data و _voters.value?.meta
  final Rx<VotersResponse?> _voters = Rx<VotersResponse?>(null);
  VotersResponse? get voters => _voters.value;

  NominationAllowance? get participationAllowance {
    final profile = ElectoralProfileController.instance;
    // Profile-specific data is not authoritative until it has loaded.
    if (profile.loading.value) return null;
    final id = profile.representedId(
      UserController.instance.userInfo.value?.id,
    );
    return voters?.meta.participationAllowances[id];
  }

  final RxBool _isSearching = false.obs;
  bool get isSearching => _isSearching.value; // ✅ يرجع bool عادي

  final searchController = TextEditingController();
  int _listGeneration = 0;
  CancelToken? _listCancel;
  Timer? _searchDebounce;
  RxnString get errorKey => fetchState.error;

  void search(String text) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      getVoters(query: {'q': text.trim()});
    });
  }

  final RxList<String> selectedVoters = <String>[].obs;

  bool isSelected(String voterId) {
    return selectedVoters.contains(voterId);
  }

  bool toggleVoter(String voterId) {
    final currentSettingInfo =
        ElectionSettingController.instance.electionSettings;
    if (selectedVoters.contains(voterId)) {
      selectedVoters.remove(voterId);
      return true;
    }
    final max = currentSettingInfo?.maxSelections ?? 0;
    if (selectedVoters.length >= max) {
      buildSnackError(
        desc: "${"you_cannot_choose_more_than".tr} $max ${"candidate".tr}",
      );
      return false;
    }
    selectedVoters.add(voterId);
    return true;
  }

  void clearSelection() {
    selectedVoters.clear();
  }

  @override
  void onClose() {
    _listGeneration++;
    fetchState.reset();
    _searchDebounce?.cancel();
    _listCancel?.cancel();
    searchController.dispose();
    super.onClose();
  }

  Future<bool> setSearch(bool value) async {
    if (value == false) {
      _searchDebounce?.cancel();
      searchController.clear();
      getVoters(query: {'q': ''});
    }
    _isSearching.value = value;
    return true;
  }

  Future<bool> refreshApp() async {
    final settingsLoaded = await ElectionSettingController.instance
        .getElectionSettings();
    if (!settingsLoaded) return false;
    await UserController.instance.getUserProfile();
    final settings = ElectionSettingController.instance;
    // Attendance and a missing stage are full-screen states. Fetching the
    // voter list here would surface a second error snack on top of them.
    if (settings.attendanceBlocked || settings.currentStage == null) {
      return true;
    }
    await getVoters();
    // Results are only served during the two publication stages; asking
    // earlier returns 403 "Results not published".
    if (settings.isResultsStage) {
      await VoitingController.instance.getVoting();
    }
    return true;
  }

  /// Clears per-account state on logout.
  void resetSession() {
    fetchState.reset();
    _lastQuery = null;
    ballotReviewRequired.value = false;
    voteOutcomeUnknown.value = false;
    _listGeneration++;
    _listCancel?.cancel();
    _listPending = null;
    _pendingQuery = null;
    _searchDebounce?.cancel();
    errorKey.value = null;
    _voters.value = null;
    _isLoading.value = false;
    selectedVoters.clear();
    searchController.clear();
    _isSearching.value = false;
    isUpdating.value = false;
  }

  /// Stage transitions invalidate the snapshot while keeping this profile's draft for review.
  void invalidateStageData() {
    fetchState.reset();
    _listGeneration++;
    _listCancel?.cancel();
    _listPending = null;
    _pendingQuery = null;
    _voters.value = null;
    _isLoading.value = false;
    errorKey.value = null;
    if (selectedVoters.isNotEmpty) ballotReviewRequired.value = true;
  }

  Future<bool>? _listPending;
  Map<String, dynamic>? _pendingQuery;
  Map<String, dynamic>? _lastQuery;

  Future<bool> getVoters({Map<String, dynamic>? query, bool force = false}) {
    final normalized = <String, dynamic>{
      ...?_lastQuery,
      ...?query,
      'q': query?['q'] ?? _lastQuery?['q'] ?? '',
    };
    final profile = Get.isRegistered<ElectoralProfileController>()
        ? ElectoralProfileController.instance.profileKey
        : 'self';
    final key = '${SessionEpoch.value}:$profile:${readQueryKey(normalized)}';
    if (fetchState.selectContext(key)) {
      _voters.value = null;
      _listGeneration++;
      _listCancel?.cancel();
      _listPending = null;
    }
    _lastQuery = normalized;
    if (!force &&
        _listPending != null &&
        mapEquals(normalized, _pendingQuery)) {
      return _listPending!;
    }
    _pendingQuery = normalized;
    late final Future<bool> pending;
    pending = _loadVoters(query: normalized).whenComplete(() {
      if (identical(_listPending, pending)) _listPending = null;
    });
    _listPending = pending;
    return pending;
  }

  Future<bool> _loadVoters({Map<String, dynamic>? query}) async {
    _listCancel?.cancel();
    final cancel = _listCancel = CancelToken();
    final generation = ++_listGeneration;
    final epoch = SessionEpoch.value;
    final profile = Get.isRegistered<ElectoralProfileController>()
        ? ElectoralProfileController.instance.profileKey
        : 'self';
    bool current() =>
        epoch == SessionEpoch.value &&
        generation == _listGeneration &&
        (!Get.isRegistered<ElectoralProfileController>() ||
            ElectoralProfileController.instance.profileKey == profile);
    errorKey.value = null;
    try {
      fetchState.begin(hasData: _voters.value != null);
      var res = await Api.getList(
        path: Paths.voters,
        query: query,
        cancelToken: cancel,
      );
      if (!current()) {
        return false;
      }
      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is List) {
        final previous = _voters.value;
        final next = VotersResponse.fromJson(res.data as Map<String, dynamic>);
        if (previous != null && selectedVoters.isNotEmpty) {
          String eligibility(VotersModel row) =>
              '${row.vCandidateStatus}:${row.attendedStatus}:${row.canbeCandidate}';
          final before = {
            for (final row in previous.data) row.id: eligibility(row),
          };
          final after = {for (final row in next.data) row.id: eligibility(row)};
          if (selectedVoters.any(
            (id) => before.containsKey(id) && before[id] != after[id],
          )) {
            ballotReviewRequired.value = true;
          }
        }
        _voters.value = next;
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
      fetchState.succeed();
      return true;
    } catch (e) {
      if (current()) {
        final ex = Api.toApiException(e);
        final retained = fetchState.fail(ex, hasData: _voters.value != null);
        if (!retained) _voters.value = null;
        // These two states already have a dedicated home screen.
        if (!retained &&
            ex.message != 'attend_required' &&
            ex.message != 'no_stage_found') {
          Api.showApiError(ex);
        }
      }
      return false;
    } finally {
      if (current()) {
        fetchState.finish();
      }
    }
  }

  Future<void> confirmCandidacy({required String voterId}) async {
    final user = UserController.instance.userInfo.value;
    if (user == null || user.id != voterId) {
      buildSnackError(desc: 'FORBIDDEN'.tr);
      return;
    }
    if (ElectionSettingController.instance.electionSettings?.cvRequired ==
            true &&
        user.cv.trim().isEmpty) {
      buildSnackError(desc: 'cv_required'.tr);
      return;
    }
    await updateVotersApi(
      fieldToUpdate: {'_id': voterId, 'vCandidateStatus': 'Confirmed'},
    );
  }

  /// Confirms or withdraws the nomination of the principal the voter acts for
  /// (through an approved, currently usable delegation). Only the principal's
  /// own record is named; the server derives it from the delegation again.
  Future<void> actOnRepresentedCandidacy({required String status}) async {
    final delegation = ElectoralProfileController.instance;
    final principal = delegation.selectedDelegation;
    if (principal == null || delegation.blocked) {
      buildSnackError(
        desc: (delegation.blockedReasonKey ?? 'delegation_not_usable').tr,
      );
      return;
    }
    if (status == 'Confirmed' &&
        ElectionSettingController.instance.electionSettings?.cvRequired ==
            true &&
        !principal.candidacy.hasCv) {
      buildSnackError(desc: 'cv_required'.tr);
      return;
    }
    await updateVotersApi(
      fieldToUpdate: {
        '_id': principal.principalId,
        'vCandidateStatus': status,
        ...delegation.delegationFields,
      },
    );
  }

  Future<void> updateVotersApi({
    required Map<String, dynamic> fieldToUpdate,
  }) async {
    if (isUpdating.value) return;
    final epoch = SessionEpoch.value;
    final delegated = fieldToUpdate.containsKey('delegationId');
    try {
      isUpdating.value = true;
      await Api.patchApi(path: Paths.voters, data: fieldToUpdate);
    } catch (e) {
      if (epoch == SessionEpoch.value) Api.showApiError(e);
    } finally {
      if (epoch == SessionEpoch.value) {
        // A delegated act changes what the delegation can still do (and a
        // refusal may mean attendance changed): revalidate it from the server.
        if (delegated) unawaited(DelegationController.instance.refreshNow());
        await getVoters(force: true);
        if (epoch == SessionEpoch.value) {
          await UserController.instance.getUserProfile(force: true);
          if (epoch == SessionEpoch.value) isUpdating.value = false;
        }
      }
    }
  }

  /// Delegated ballot. The proxy's own `voteStatus` is not the right
  /// authority here (the entitlement being used is the principal's), so the
  /// outcome is never inferred from it. The server is idempotent per
  /// represented voter, which makes a retry after an unknown outcome safe:
  /// it answers ALREADY_VOTED if the first attempt was recorded.
  Future<VoteSubmitOutcome> _submitDelegatedVote(
    Map<String, dynamic> data,
    String delegationId,
  ) async {
    final profile = ElectoralProfileController.instance;
    final delegation = DelegationController.instance;
    final principal = profile.selectedDelegation;
    // The ballot is bound to the profile that started it: never to another one.
    if (principal == null || principal.id != delegationId) {
      buildSnackError(desc: 'delegation_not_usable'.tr);
      return VoteSubmitOutcome.rejected;
    }
    // Not usable right now (for example the principal is present): never sent.
    if (profile.blocked) {
      buildSnackError(
        desc: (profile.blockedReasonKey ?? 'delegation_not_usable').tr,
      );
      return VoteSubmitOutcome.rejected;
    }
    isUpdating.value = true;
    final epoch = SessionEpoch.value;
    try {
      await Api.postApi(path: Paths.voting, data: data);
      if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
      selectedVoters.clear();
      buildSnackSuccess(
        desc: 'vote_submitted_on_behalf_of'.trParams({
          'name': principal.principalName,
        }),
      );
      unawaited(delegation.fetch());
      return VoteSubmitOutcome.recorded;
    } catch (e) {
      if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
      final ex = Api.toApiException(e);
      if (ex.message == 'ALREADY_VOTED' ||
          ex.message == 'you_have_already_voted') {
        selectedVoters.clear();
        Api.showApiError(ex);
        return VoteSubmitOutcome.alreadyVoted;
      }
      if (ex.indeterminate) {
        buildSnackError(desc: 'vote_status_unknown'.tr);
        return VoteSubmitOutcome.unknown;
      }
      unawaited(delegation.fetch());
      Api.showApiError(ex);
      return VoteSubmitOutcome.rejected;
    } finally {
      if (epoch == SessionEpoch.value) isUpdating.value = false;
    }
  }

  /// Casts the ballot exactly once.
  ///
  /// The backend is the authority on duplicates (one atomic transaction per
  /// voter). This method only prevents accidental resubmission and, when the
  /// outcome is unknown (timeout / dropped connection / 5xx), re-reads the
  /// voter's authoritative `voteStatus` instead of assuming failure. It never
  /// retries the POST automatically.
  Future<VoteSubmitOutcome> submitVoting({
    required Map<String, dynamic> data,
  }) async {
    if (isUpdating.value) return VoteSubmitOutcome.ignored;
    // `delegationId` present: the ballot is cast for a principal who
    // delegated to the signed-in voter. The represented voter is derived by
    // the server from the delegation; the client never names it.
    final delegationId = data['delegationId'] as String?;
    if (delegationId != null) return _submitDelegatedVote(data, delegationId);
    if (UserController.instance.userInfo.value?.voteStatus ==
        VoteStatus.voted) {
      buildSnackError(desc: 'you_have_already_voted'.tr);
      return VoteSubmitOutcome.alreadyVoted;
    }
    isUpdating.value = true;
    final epoch = SessionEpoch.value;
    try {
      if (voteOutcomeUnknown.value) {
        await UserController.instance.getUserProfile(force: true);
        if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
        final user = UserController.instance;
        if (user.errorKey.value != null || user.userInfo.value == null) {
          buildSnackError(desc: 'vote_status_unknown'.tr);
          return VoteSubmitOutcome.unknown;
        }
        voteOutcomeUnknown.value = false;
        if (user.userInfo.value?.voteStatus == VoteStatus.voted) {
          selectedVoters.clear();
          return VoteSubmitOutcome.alreadyVoted;
        }
      }
      await Api.postApi(path: Paths.voting, data: data);
      if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
      voteOutcomeUnknown.value = false;
      UserController.instance.invalidatePendingProfile();
      UserController.instance.userInfo.value = UserController
          .instance
          .userInfo
          .value
          ?.copyWith(voteStatus: VoteStatus.voted);
      selectedVoters.clear();
      buildSnackSuccess(desc: "vote_submitted_successfully".tr);
      await UserController.instance.getUserProfile(force: true);
      if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
      return VoteSubmitOutcome.recorded;
    } catch (e) {
      if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
      final ex = Api.toApiException(e);
      if (ex.message == 'ALREADY_VOTED' ||
          ex.message == 'you_have_already_voted') {
        selectedVoters.clear();
        await UserController.instance.getUserProfile(force: true);
        if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
        Api.showApiError(ex);
        return VoteSubmitOutcome.alreadyVoted;
      }
      if (ex.indeterminate) {
        voteOutcomeUnknown.value = true;
        // The ballot may have been committed before the response was lost.
        await UserController.instance.getUserProfile(force: true);
        if (epoch != SessionEpoch.value) return VoteSubmitOutcome.ignored;
        final status = UserController.instance.userInfo.value?.voteStatus;
        if (status == VoteStatus.voted) {
          voteOutcomeUnknown.value = false;
          selectedVoters.clear();
          buildSnackSuccess(desc: "vote_submitted_successfully".tr);
          return VoteSubmitOutcome.recorded;
        }
        buildSnackError(desc: 'vote_status_unknown'.tr);
        return VoteSubmitOutcome.unknown;
      }
      Api.showApiError(ex);
      return VoteSubmitOutcome.rejected;
    } finally {
      if (epoch == SessionEpoch.value) isUpdating.value = false;
    }
  }
}
