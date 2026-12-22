import 'dart:math' as math;

/// Authoritative, unfiltered counts for one represented voter. Missing metadata
/// remains unknown: the client must not infer allowance from a paginated list.
class NominationAllowance {
  final int voteCount;
  final int nominationCount;
  final int endorsementCount;

  const NominationAllowance({
    required this.voteCount,
    required this.nominationCount,
    required this.endorsementCount,
  });

  int get remainingCount =>
      math.max(0, voteCount - (nominationCount + endorsementCount));

  factory NominationAllowance.fromJson(Map<String, dynamic> json) =>
      NominationAllowance(
        voteCount: (json['voteCount'] as num).toInt(),
        nominationCount: (json['nominationCount'] as num).toInt(),
        endorsementCount: (json['endorsementCount'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
    'voteCount': voteCount,
    'nominationCount': nominationCount,
    'endorsementCount': endorsementCount,
    'remainingCount': remainingCount,
  };
}
