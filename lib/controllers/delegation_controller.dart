import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/delegation.dart';
import 'package:election/utils/function/delegation_validation.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

/// Every attendance-required electoral action a delegation can be used for.
/// The participation identity belongs to ONE action at a time.
enum DelegatedAction { vote, nominate, endorse, appeal, confirm, withdraw }

/// Election delegations: the voter's own requests (principal), the approvals
/// that name them as proxy, and the participation identity chosen for the
/// current action. Everything is cleared on logout, account switch and when the
/// election changes, so a principal is never carried over between sessions.
class DelegationController extends GetxController {
  static DelegationController get instance => Get.find();

  final data = Rxn<MyDelegationsResponse>();
  final isLoading = false.obs;
  final isSubmitting = false.obs;
  final errorKey = RxnString();

  /// Id of the approved delegation the voter acts under, or null for "myself".
  /// Chosen explicitly by the voter; never replaced silently.
  final selectedDelegationId = RxnString();

  /// The electoral action the current choice was made for. Entering a
  /// different action starts again from "myself".
  final selectedAction = Rxn<DelegatedAction>();

  /// The chosen delegation is no longer approved (revoked, cancelled...). The
  /// voter must choose again; it is NOT replaced by "myself" behind their back.
  final selectionLost = false.obs;

  int _generation = 0;
  bool _fetching = false;

  List<AssignedDelegation> get assigned =>
      data.value?.asProxy ?? const <AssignedDelegation>[];
  MyDelegation? get latest => data.value?.latest;

  /// Server decision (server clock) from the election settings snapshot.
  /// Falls back to the delegations response; false when neither is known.
  DelegationAccess get access {
    final fromSettings = Get.isRegistered<ElectionSettingController>()
        ? ElectionSettingController.instance.electionSettings?.delegation.access
        : null;
    return fromSettings ??
        data.value?.snapshot.access ??
        const DelegationAccess();
  }

  bool get canRequest => access.canRequest;

  /// The proxy is present in an attendance-required stage (a precondition; the
  /// per-delegation [AssignedDelegation.availability] also needs the
  /// principal to be absent).
  bool get proxyCanActNow =>
      (data.value?.snapshot.access.proxyCanActNow ?? false) ||
      access.proxyCanActNow;

  /// Approved delegations only: those are the ones a voter can be offered.
  List<AssignedDelegation> get offered => assigned;

  /// Whom the signed-in voter acts for in the current action: the principal of
  /// the chosen delegation, otherwise the voter themself ([self]).
  String? representedId(String? self) =>
      selectedDelegation?.principalId ??
      (selectedDelegationId.value == null ? self : null);

  /// Why the chosen identity cannot be used right now, or null when it can
  /// (also null for "myself"). A vanished delegation is reported too.
  String? get blockedReasonKey {
    if (selectedDelegationId.value == null) return null;
    final d = selectedDelegation;
    if (d == null) return 'delegation_unavailable_generic';
    return d.usable ? null : d.availability.explanationKey;
  }

  bool get blocked => blockedReasonKey != null;

  /// The request fields that carry the delegation (empty for "myself" and
  /// whenever the choice is not usable: nothing is ever sent for a blocked
  /// identity).
  Map<String, dynamic> get delegationFields {
    final d = selectedDelegation;
    return d != null && d.usable ? {'delegationId': d.id} : const {};
  }

  /// Called when an action screen/sheet appears. A choice made for another
  /// action never carries over.
  void enterAction(DelegatedAction action) {
    if (selectedAction.value != action) {
      if (action == DelegatedAction.vote &&
          Get.isRegistered<VoterController>()) {
        VoterController.instance.clearSelection();
      }
      selectedDelegationId.value = null;
      selectionLost.value = false;
      selectedAction.value = action;
    }
  }

  /// Called when an action screen/sheet goes away.
  void leaveAction(DelegatedAction action) {
    if (selectedAction.value == action) {
      selectedDelegationId.value = null;
      selectionLost.value = false;
      selectedAction.value = null;
    }
  }

  AssignedDelegation? get selectedDelegation {
    final id = selectedDelegationId.value;
    if (id == null) return null;
    for (final d in assigned) {
      if (d.id == id) return d;
    }
    return null;
  }

  void selectIdentity(String? delegationId) {
    if (selectedAction.value == DelegatedAction.vote &&
        selectedDelegationId.value != delegationId &&
        Get.isRegistered<VoterController>()) {
      VoterController.instance.clearSelection();
    }
    selectedDelegationId.value = delegationId;
    selectionLost.value = false;
  }

  void resetSession() {
    _generation++;
    _fetching = false;
    data.value = null;
    isLoading.value = false;
    isSubmitting.value = false;
    errorKey.value = null;
    selectedDelegationId.value = null;
    selectedAction.value = null;
    selectionLost.value = false;
  }

  Future<bool> fetch() async {
    if (_fetching) return false;
    _fetching = true;
    final generation = ++_generation;
    final epoch = SessionEpoch.value;
    errorKey.value = null;
    try {
      isLoading.value = data.value == null;
      final res = await Api.getApi(path: Paths.delegations);
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      final body = res.data;
      if (body is Map && body['ok'] == true && body['data'] is Map) {
        final next = MyDelegationsResponse.fromJson(
          Map<String, dynamic>.from(body['data'] as Map),
        );
        data.value = next;
        final selected = selectedDelegationId.value;
        if (selected != null && !next.asProxy.any((d) => d.id == selected)) {
          selectionLost.value = true;
        }
        return true;
      }
      throw ApiException('INVALID_RESPONSE');
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        errorKey.value = Api.toApiException(e).message;
      }
      return false;
    } finally {
      if (generation == _generation) {
        _fetching = false;
        isLoading.value = false;
      } else {
        _fetching = false;
      }
    }
  }

  Future<String> _upload(XFile image) async {
    final form = dio.FormData.fromMap({
      'file': await dio.MultipartFile.fromFile(image.path),
      'directory': 'delegations',
    });
    final url = await Api.uploadFile(path: Paths.storage, formData: form);
    if (url == null || url.trim().isEmpty) {
      throw ApiException('INVALID_RESPONSE');
    }
    return url;
  }

  /// Returns null on success, otherwise the translation key of the problem.
  /// A second tap while a request is running is ignored.
  Future<String?> submit({required String phone, required XFile? image}) async {
    if (isSubmitting.value) return 'loading';
    final phoneError = delegationPhoneError(phone);
    if (phoneError != null) return phoneError;
    final bytes = image == null ? null : await File(image.path).length();
    final imageError = delegationImageError(path: image?.path, bytes: bytes);
    if (imageError != null) return imageError;

    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      final documentUrl = await _upload(image!);
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      await Api.postApi(
        path: Paths.delegations,
        data: {'proxyPhone': phone.trim(), 'documentUrl': documentUrl},
      );
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(fetch());
      unawaited(ElectionSettingController.instance.getElectionSettings());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }

  /// Changes a still-pending request (proxy phone and/or document).
  Future<String?> editPending({
    required String id,
    String? phone,
    XFile? image,
  }) async {
    if (isSubmitting.value) return 'loading';
    if (phone != null && delegationPhoneError(phone) != null) {
      return delegationPhoneError(phone);
    }
    if (image != null) {
      final err = delegationImageError(
        path: image.path,
        bytes: await File(image.path).length(),
      );
      if (err != null) return err;
    }
    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      final documentUrl = image == null ? null : await _upload(image);
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      await Api.patchApi(
        path: Paths.delegations,
        data: {
          '_id': id,
          'proxyPhone': ?phone?.trim(),
          'documentUrl': ?documentUrl,
        },
      );
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(fetch());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }

  Future<String?> cancelPending(String id) async {
    if (isSubmitting.value) return 'loading';
    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      await Api.deleteApi(path: Paths.delegations, data: {'id': id});
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(fetch());
      unawaited(ElectionSettingController.instance.getElectionSettings());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }
}
