// voter_model.dart
class ResultMeta {
  final String? stageName;
  final int page;
  final int limit;
  final int total;
  final int pages;

  ResultMeta({
    this.stageName,
    required this.page,
    required this.limit,
    required this.total,
    required this.pages,
  });

  factory ResultMeta.fromJson(Map<String, dynamic> json) {
    return ResultMeta(
      stageName: json['stageName'] is String
          ? json['stageName'] as String
          : null,
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? 0,
      pages: (json['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    if (stageName != null) 'stageName': stageName,
    'page': page,
    'limit': limit,
    'total': total,
    'pages': pages,
  };
}

class ResultResponse {
  final List<ResultModel> data;
  final ResultMeta meta;

  ResultResponse({required this.data, ResultMeta? meta})
    : meta = meta ?? ResultMeta(page: 1, limit: 20, total: 0, pages: 1);

  factory ResultResponse.fromJson(Map<String, dynamic> json) {
    return ResultResponse(
      data: ((json['data'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => ResultModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      meta: json['meta'] != null && json['meta'] is Map<String, dynamic>
          ? ResultMeta.fromJson(json['meta'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ResultModel {
  final String id;
  final String candidateId;
  final String photoURL;
  final String fullName;
  final int votes;

  /// Standard competition rank computed by the server over true totals
  /// (ties share a rank). 0 when an older backend does not send it.
  final int rank;

  /// When false the server redacted the tally (`votes` is sent as 0) and the
  /// UI must not present it as a real count.
  final bool voteCountsVisible;

  ResultModel({
    required this.id,
    required this.candidateId,
    required this.photoURL,
    required this.fullName,
    required this.votes,
    this.rank = 0,
    this.voteCountsVisible = true,
  });

  factory ResultModel.fromJson(Map<String, dynamic> json) {
    final votes = json['votes'];
    final rank = json['rank'];
    final visible = json['voteCountsVisible'];
    return ResultModel(
      id: (json['_id'] ?? '').toString(),
      candidateId: (json['candidateId'] ?? '').toString(),
      photoURL: (json['photoURL'] ?? json['photo'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      votes: votes is num ? votes.toInt() : 0,
      rank: rank is num ? rank.toInt() : 0,
      voteCountsVisible: visible is bool ? visible : true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'candidateId': candidateId,
      'photoURL': photoURL,
      'fullName': fullName,
      'votes': votes,
      'rank': rank,
      'voteCountsVisible': voteCountsVisible,
    };
  }

  @override
  String toString() {
    return 'ResultModel(candidateId: $candidateId, fullName: $fullName, votes: $votes, rank: $rank, visible: $voteCountsVisible)';
  }

  ResultModel copyWith({
    String? id,
    String? candidateId,
    String? photoURL,
    String? fullName,
    int? votes,
    int? rank,
    bool? voteCountsVisible,
  }) {
    return ResultModel(
      id: id ?? this.id,
      candidateId: candidateId ?? this.candidateId,
      photoURL: photoURL ?? this.photoURL,
      fullName: fullName ?? this.fullName,
      votes: votes ?? this.votes,
      rank: rank ?? this.rank,
      voteCountsVisible: voteCountsVisible ?? this.voteCountsVisible,
    );
  }
}

/// Share of [votes] over [totalVoters], clamped to 0..1.
double resultShare(int votes, int totalVoters) =>
    totalVoters <= 0 ? 0 : (votes / totalVoters).clamp(0, 1).toDouble();
