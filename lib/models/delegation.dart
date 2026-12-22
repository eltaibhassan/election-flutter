// Election delegations (the voter who cannot attend is the *principal*; the
// registered voter who acts for them is the *proxy*).

int _int(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);

bool _bool(dynamic v, bool fallback) => v is bool ? v : fallback;

String _str(dynamic v) => (v ?? '').toString();

enum DelegationStatus { pending, approved, rejected, cancelled, revoked }

DelegationStatus delegationStatusFromJson(dynamic v) {
  switch (_str(v).toLowerCase()) {
    case 'approved':
      return DelegationStatus.approved;
    case 'rejected':
      return DelegationStatus.rejected;
    case 'cancelled':
      return DelegationStatus.cancelled;
    case 'revoked':
      return DelegationStatus.revoked;
    default:
      return DelegationStatus.pending;
  }
}

/// Server computed snapshot: whether the "Delegate a Voter" button may be
/// shown. It is evaluated on the server clock; the API re-checks every rule.
class DelegationAccess {
  final bool canRequest;
  final String? reason;

  /// An approved delegation is usable only while the proxy is marked present
  /// in a stage that requires attendance.
  final bool proxyCanActNow;
  final int checkedAt;

  const DelegationAccess({
    this.canRequest = false,
    this.reason,
    this.proxyCanActNow = false,
    this.checkedAt = 0,
  });

  factory DelegationAccess.fromJson(dynamic json) {
    if (json is! Map) return const DelegationAccess();
    return DelegationAccess(
      canRequest: _bool(json['canRequest'], false),
      reason: json['reason'] == null ? null : _str(json['reason']),
      proxyCanActNow: _bool(json['proxyCanActNow'], false),
      checkedAt: _int(json['checkedAt']),
    );
  }
}

/// The three election settings plus the voter-specific [access].
class DelegationSnapshot {
  final bool enabled;

  /// Unix milliseconds. 0 = not configured.
  final int startDate;

  /// 0 = not configured (never "unlimited").
  final int maxPerVoter;
  final bool configured;
  final bool open;
  final DelegationAccess access;

  const DelegationSnapshot({
    this.enabled = false,
    this.startDate = 0,
    this.maxPerVoter = 0,
    this.configured = false,
    this.open = false,
    this.access = const DelegationAccess(),
  });

  factory DelegationSnapshot.fromJson(dynamic json) {
    if (json is! Map) return const DelegationSnapshot();
    return DelegationSnapshot(
      enabled: _bool(json['enabled'], false),
      startDate: _int(json['startDate']),
      maxPerVoter: _int(json['maxPerVoter']),
      configured: _bool(json['configured'], false),
      open: _bool(json['open'], false),
      access: DelegationAccess.fromJson(json['access']),
    );
  }
}

/// Operational availability of an approved delegation, computed by the server
/// from the CURRENT attendance of both voters. It is never persisted and never
/// changes the delegation's `approved` status.
class DelegationAvailability {
  final bool usable;

  /// Server error code explaining why it is not usable (null when usable).
  final String? reason;
  const DelegationAvailability({this.usable = false, this.reason});

  factory DelegationAvailability.fromJson(dynamic json) {
    if (json is! Map) return const DelegationAvailability();
    return DelegationAvailability(
      usable: _bool(json['usable'], false),
      reason: json['reason'] == null ? null : _str(json['reason']),
    );
  }

  bool get principalPresent => reason == 'DELEGATION_PRINCIPAL_PRESENT';
  bool get proxyAbsent => reason == 'DELEGATION_PROXY_NOT_ATTENDED';

  /// Translation key of the explanation shown to the voter.
  String get explanationKey => usable
      ? ''
      : principalPresent
      ? 'delegation_unavailable_principal_present'
      : proxyAbsent
      ? 'delegation_unavailable_proxy_absent'
      : 'delegation_unavailable_generic';
}

/// The principal's own candidacy as published in the candidate lists. It lets
/// a proxy confirm or withdraw the nomination for them. [hasCv] is a flag only:
/// the CV link itself is never sent.
class PrincipalCandidacy {
  final String? status;
  final bool canBeCandidate;
  final bool hasCv;
  const PrincipalCandidacy({
    this.status,
    this.canBeCandidate = true,
    this.hasCv = false,
  });

  factory PrincipalCandidacy.fromJson(dynamic json) {
    if (json is! Map) return const PrincipalCandidacy();
    return PrincipalCandidacy(
      status: json['status'] == null ? null : _str(json['status']),
      canBeCandidate: _bool(json['canBeCandidate'], true),
      hasCv: _bool(json['hasCv'], false),
    );
  }

  bool get awaitingConfirmation => status == 'Seconded' && canBeCandidate;
}

class DelegationProxy {
  final String id;
  final String fullName;
  final String phone;
  const DelegationProxy({
    required this.id,
    required this.fullName,
    required this.phone,
  });

  factory DelegationProxy.fromJson(Map json) => DelegationProxy(
    id: _str(json['_id']),
    fullName: _str(json['fullName']),
    phone: _str(json['phone']),
  );
}

/// One of the signed-in voter's own requests.
class MyDelegation {
  final String id;
  final DelegationStatus status;
  final DateTime? createdAt;
  final String rejectionReason;
  final String revocationReason;
  final String documentUrl;
  final DelegationProxy? proxy;

  /// Only present for approved requests.
  final DelegationAvailability? availability;

  const MyDelegation({
    required this.id,
    required this.status,
    this.createdAt,
    this.rejectionReason = '',
    this.revocationReason = '',
    this.documentUrl = '',
    this.proxy,
    this.availability,
  });

  factory MyDelegation.fromJson(Map<String, dynamic> json) => MyDelegation(
    id: _str(json['_id']),
    status: delegationStatusFromJson(json['status']),
    createdAt: DateTime.tryParse(_str(json['createdAt']))?.toLocal(),
    rejectionReason: _str(json['rejectionReason']),
    revocationReason: _str(json['revocationReason']),
    documentUrl: _str(json['documentUrl']),
    proxy: json['proxy'] is Map
        ? DelegationProxy.fromJson(json['proxy'])
        : null,
    availability: json['availability'] is Map
        ? DelegationAvailability.fromJson(json['availability'])
        : null,
  );

  bool get isPending => status == DelegationStatus.pending;
}

/// An approved delegation naming the signed-in voter as proxy. Only the
/// principal's name is ever disclosed to the proxy.
class AssignedDelegation {
  final String id;
  final String principalId;
  final String principalName;
  final String principalPhotoUrl;

  /// Whether this principal's single ballot was already cast (never the choice).
  final bool principalVoted;

  /// Whether it can be used right now (principal absent, proxy present...).
  final DelegationAvailability availability;
  final PrincipalCandidacy candidacy;
  const AssignedDelegation({
    required this.id,
    required this.principalId,
    required this.principalName,
    this.principalPhotoUrl = '',
    this.principalVoted = false,
    // Fail closed: a response without availability is not usable.
    this.availability = const DelegationAvailability(),
    this.candidacy = const PrincipalCandidacy(),
  });

  factory AssignedDelegation.fromJson(Map<String, dynamic> json) {
    final principal = json['principal'] is Map ? json['principal'] as Map : {};
    return AssignedDelegation(
      id: _str(json['_id']),
      principalId: _str(principal['_id']),
      principalName: _str(principal['fullName']),
      principalPhotoUrl: _str(principal['photoURL']),
      principalVoted: _str(principal['voteStatus']) == 'Voted',
      availability: DelegationAvailability.fromJson(json['availability']),
      candidacy: PrincipalCandidacy.fromJson(principal['candidacy']),
    );
  }

  bool get usable => availability.usable;
}

class MyDelegationsResponse {
  final List<MyDelegation> asPrincipal;
  final List<AssignedDelegation> asProxy;
  final DelegationSnapshot snapshot;
  final int serverTime;

  const MyDelegationsResponse({
    this.asPrincipal = const [],
    this.asProxy = const [],
    this.snapshot = const DelegationSnapshot(),
    this.serverTime = 0,
  });

  factory MyDelegationsResponse.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
        (v is List ? v : const [])
            .whereType<Map>()
            .map((e) => f(Map<String, dynamic>.from(e)))
            .toList();
    return MyDelegationsResponse(
      asPrincipal: list(json['asPrincipal'], MyDelegation.fromJson),
      asProxy: list(json['asProxy'], AssignedDelegation.fromJson),
      snapshot: DelegationSnapshot.fromJson({
        ...(json['settings'] is Map ? json['settings'] as Map : const {}),
        'access': json['access'],
      }),
      serverTime: _int(json['serverTime']),
    );
  }

  /// The newest request is first (the API sorts newest first).
  MyDelegation? get latest => asPrincipal.isEmpty ? null : asPrincipal.first;
}
