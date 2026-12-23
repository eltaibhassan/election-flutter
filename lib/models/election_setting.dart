import 'package:election/models/delegation.dart';
import 'package:election/models/voters.dart';

int _asInt(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);

bool _asBool(dynamic v, bool fallback) => v is bool ? v : fallback;

/// Platforms voters may use (`voterAccessMode`). An election stored without
/// the field, or a payload from an older backend, reads as [both].
enum VoterAccessMode {
  both,
  web,
  mobile;

  static VoterAccessMode fromJson(dynamic value) {
    switch (value?.toString()) {
      case 'web':
        return VoterAccessMode.web;
      case 'mobile':
        return VoterAccessMode.mobile;
      default:
        return VoterAccessMode.both;
    }
  }

  String toJson() => name;
}

/// The server's decision for the platform this app was verified as
/// (Firebase App Check). It is a status for the UI, never a permission the
/// client grants itself: the API rejects prohibited requests regardless.
class PlatformAccessModel {
  final bool allowed;
  final int checkedAt;

  const PlatformAccessModel({required this.allowed, this.checkedAt = 0});

  factory PlatformAccessModel.fromJson(Map<String, dynamic> json) =>
      PlatformAccessModel(
        allowed: json['allowed'] != false,
        checkedAt: _asInt(json['checkedAt']),
      );
}

class StageModel {
  final String name;
  final int startDate;
  final int endDate;
  final bool enabled;

  /// Per-stage since the backend moved it off the election document
  /// (`IStage.attendRequired`, schema default `true`).
  final bool attendRequired;

  StageModel({
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.enabled,
    this.attendRequired = true,
  });

  factory StageModel.fromJson(Map<String, dynamic> json) {
    return StageModel(
      name: (json['name'] ?? '').toString(),
      startDate: _asInt(json['startDate']),
      endDate: _asInt(json['endDate']),
      enabled: _asBool(json['enabled'], false),
      attendRequired: _asBool(json['attendRequired'], true),
    );
  }

  bool isActiveAt(int nowMs) =>
      enabled && startDate <= nowMs && endDate >= nowMs;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'startDate': startDate,
      'endDate': endDate,
      'enabled': enabled,
      'attendRequired': attendRequired,
    };
  }

  @override
  String toString() {
    return 'StageModel(name: $name, startDate: $startDate, endDate: $endDate, enabled: $enabled)';
  }
}

class ElectionSettingModel {
  final StageAccessModel? stageAccess;
  final String id;
  final String logo;
  final String name;
  final String phone;
  final String whatsapp;
  final String email;
  final List<StageModel> stages;
  final int loginStartDate;
  final int loginEndDate;
  final bool attendRequired;
  final bool cvRequired;
  final int voteCount;
  final int reserveCount;
  final bool showSubscriptionCount;
  final bool showAllCandidateVotes;
  final bool showResultOnMobile;
  final String voteCommonMessage;
  final String pollCommonMessage;

  /// Delegation settings, exactly as stored (Unix milliseconds; 0 = not
  /// configured, never "unlimited"). Older elections read as disabled / 0 / 0.
  final bool enableDelegation;
  final int delegationStartDate;
  final int maxDelegationsPerVoter;

  /// Platforms voters may use, and the server's decision for this app.
  final VoterAccessMode voterAccessMode;
  final PlatformAccessModel? platformAccess;

  /// Voter specific, computed on the server: whether the "Delegate a Voter"
  /// button may be shown right now.
  final DelegationSnapshot delegation;

  ElectionSettingModel({
    this.stageAccess,
    required this.id,
    required this.logo,
    required this.name,
    required this.phone,
    required this.whatsapp,
    required this.email,
    required this.stages,
    required this.loginStartDate,
    required this.loginEndDate,
    required this.attendRequired,
    required this.cvRequired,
    required this.voteCount,
    required this.reserveCount,
    required this.showSubscriptionCount,
    required this.showAllCandidateVotes,
    required this.showResultOnMobile,
    required this.voteCommonMessage,
    required this.pollCommonMessage,
    this.enableDelegation = false,
    this.delegationStartDate = 0,
    this.maxDelegationsPerVoter = 0,
    this.voterAccessMode = VoterAccessMode.both,
    this.platformAccess,
    this.delegation = const DelegationSnapshot(),
  });

  /// This app is a mobile client: the election's `web` mode excludes it. The
  /// server's verified decision wins; the stored mode is the fallback for
  /// payloads that carry none.
  bool get platformRestricted => platformAccess != null
      ? !platformAccess!.allowed
      : voterAccessMode == VoterAccessMode.web;

  factory ElectionSettingModel.fromJson(Map<String, dynamic> json) {
    final stagesJson = (json['stages'] as List?) ?? const [];

    return ElectionSettingModel(
      stageAccess: json['stageAccess'] is Map
          ? StageAccessModel.fromJson(
              Map<String, dynamic>.from(json['stageAccess'] as Map),
            )
          : null,
      id: (json['_id'] ?? '').toString(),
      logo: (json['logo'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      whatsapp: (json['whatsapp'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      stages: stagesJson
          .whereType<Map>()
          .map((e) => StageModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),

      loginStartDate: _asInt(json['loginStartDate']),
      loginEndDate: _asInt(json['loginEndDate']),
      // Legacy election-level flag; the backend no longer sends it. Kept for
      // older payloads only. Use `currentStage(now)?.attendRequired`.
      attendRequired: _asBool(json['attendRequired'], false),
      cvRequired: _asBool(json['cvRequired'], false),
      voteCount: _asInt(json['voteCount']),
      reserveCount: _asInt(json['reserveCount']),
      showSubscriptionCount: _asBool(json['showSubscriptionCount'], false),
      showAllCandidateVotes: _asBool(json['showAllCandidateVotes'], false),
      showResultOnMobile: _asBool(json['showResultOnMobile'], false),
      voteCommonMessage: (json['voteCommonMessage'] ?? '').toString(),
      pollCommonMessage: (json['pollCommonMessage'] ?? '').toString(),
      enableDelegation: _asBool(json['enableDelegation'], false),
      delegationStartDate: _asInt(json['delegationStartDate']),
      maxDelegationsPerVoter: _asInt(json['maxDelegationsPerVoter']),
      voterAccessMode: VoterAccessMode.fromJson(json['voterAccessMode']),
      platformAccess: json['platformAccess'] is Map
          ? PlatformAccessModel.fromJson(
              Map<String, dynamic>.from(json['platformAccess'] as Map),
            )
          : null,
      delegation: DelegationSnapshot.fromJson(json['delegation']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'logo': logo,
      'name': name,
      'phone': phone,
      'whatsapp': whatsapp,
      'email': email,
      'stages': stages.map((e) => e.toJson()).toList(),
      'loginStartDate': loginStartDate,
      'loginEndDate': loginEndDate,
      'attendRequired': attendRequired,
      'cvRequired': cvRequired,
      'voteCount': voteCount,
      'reserveCount': reserveCount,
      'showSubscriptionCount': showSubscriptionCount,
      'showAllCandidateVotes': showAllCandidateVotes,
      'showResultOnMobile': showResultOnMobile,
      'voteCommonMessage': voteCommonMessage,
      'pollCommonMessage': pollCommonMessage,
      'enableDelegation': enableDelegation,
      'delegationStartDate': delegationStartDate,
      'maxDelegationsPerVoter': maxDelegationsPerVoter,
      'voterAccessMode': voterAccessMode.toJson(),
    };
  }

  /// First enabled stage containing [nowMs], mirroring the backend.
  StageModel? currentStage(int nowMs) {
    for (final s in stages) {
      if (s.isActiveAt(nowMs)) return s;
    }
    return null;
  }

  /// Backend fallback when `voteCount` is unset (`DEFAULT_MAX_SELECTIONS`).
  int get maxSelections => voteCount > 0 ? voteCount : 13;

  @override
  String toString() {
    return 'SettingsModel(id: $id, name: $name, phone: $phone, stages: ${stages.length})';
  }
}

/// A fresh, voter-specific snapshot supplied by the settings API.
class StageAccessModel {
  final StageModel? stage;
  final AttendedStatus attendedStatus;
  final int checkedAt;

  StageAccessModel({
    required this.stage,
    required this.attendedStatus,
    required this.checkedAt,
  });

  factory StageAccessModel.fromJson(Map<String, dynamic> json) =>
      StageAccessModel(
        stage: json['stage'] is Map
            ? StageModel.fromJson(
                Map<String, dynamic>.from(json['stage'] as Map),
              )
            : null,
        attendedStatus: vAttendedStatusFromJson(json['attendedStatus']),
        checkedAt: _asInt(json['checkedAt']),
      );
}

class ElectionSettingResponse {
  final ElectionSettingModel data;

  ElectionSettingResponse({required this.data});

  factory ElectionSettingResponse.fromJson(Map<String, dynamic> json) {
    return ElectionSettingResponse(
      data: ElectionSettingModel.fromJson(json['data'] as Map<String, dynamic>),
    );
  }
}
