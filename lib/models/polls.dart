class PollResponse {
  final PollModel data;

  PollResponse({required this.data});

  factory PollResponse.fromJson(Map<String, dynamic> json) {
    return PollResponse(
      data: PollModel.fromJson(json['data'] as Map<String, dynamic>),
    );
  }
}

/// Where a poll is in its schedule, as far as the app can tell.
enum PollPhase { upcoming, active, ended }

class PollModel {
  final String? id;
  final String title;
  final String? description;
  final String status;
  final int startDate;
  final int endDate;
  final bool hasParticipated;
  final bool canViewResults;
  final List<PollQuestionModel> questions;
  final List<PollResultQuestionModel> results;

  /// Backend `phase` (`active`/`ended`); null from older backends.
  final String? phase;

  /// Backend clock (epoch ms) when the response was built; null if absent.
  final int? serverTime;

  /// Device clock when the response was decoded, to advance [serverTime].
  final DateTime? receivedAt;

  const PollModel({
    this.id,
    required this.title,
    this.description,
    required this.status,
    required this.startDate,
    required this.endDate,
    required this.hasParticipated,
    required this.canViewResults,
    required this.questions,
    required this.results,
    this.phase,
    this.serverTime,
    this.receivedAt,
  });

  /// The backend's current time (device time if the backend sent none).
  /// Elapsed device time is added to the server timestamp, so a wrong device
  /// clock does not change whether a poll is open.
  int serverNowMs([DateTime? now]) {
    final device = now ?? DateTime.now();
    final base = serverTime;
    final at = receivedAt;
    if (base == null || base <= 0 || at == null) {
      return device.millisecondsSinceEpoch;
    }
    final elapsed = device.difference(at).inMilliseconds;
    return base + (elapsed < 0 ? 0 : elapsed);
  }

  /// The backend decides the phase. The app only notices an active poll
  /// passing its end while the screen is open. Older backends send no phase,
  /// so the dates decide, as before.
  PollPhase phaseAt([DateTime? now]) {
    final current = serverNowMs(now);
    switch (phase) {
      case 'ended':
        return PollPhase.ended;
      case 'active':
        return current > endDate ? PollPhase.ended : PollPhase.active;
    }
    if (current < startDate) return PollPhase.upcoming;
    if (current > endDate) return PollPhase.ended;
    return PollPhase.active;
  }

  PollModel copyWith({
    String? id,
    String? title,
    String? description,
    String? status,
    int? startDate,
    int? endDate,
    bool? hasParticipated,
    bool? canViewResults,
    List<PollQuestionModel>? questions,
    List<PollResultQuestionModel>? results,
  }) {
    return PollModel(
      phase: phase,
      serverTime: serverTime,
      receivedAt: receivedAt,
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      hasParticipated: hasParticipated ?? this.hasParticipated,
      canViewResults: canViewResults ?? this.canViewResults,
      questions: questions ?? this.questions,
      results: results ?? this.results,
    );
  }

  factory PollModel.fromJson(
    Map<String, dynamic> json, {
    DateTime? receivedAt,
  }) {
    final phase = json['phase'];
    final serverTime = json['serverTime'];
    return PollModel(
      phase: phase == 'active' || phase == 'ended' ? phase as String : null,
      serverTime: serverTime is num && serverTime > 0
          ? serverTime.toInt()
          : null,
      receivedAt: receivedAt ?? DateTime.now(),
      id: json['_id']?.toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      status: (json['status'] ?? '').toString(),
      startDate: _toInt(json['startDate']),
      endDate: _toInt(json['endDate']),
      hasParticipated: json['hasParticipated'] == true,
      canViewResults: json['canViewResults'] == true,
      questions: json['questions'] is List
          ? (json['questions'] as List)
                .map(
                  (e) =>
                      PollQuestionModel.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <PollQuestionModel>[],
      results: json['results'] is List
          ? (json['results'] as List)
                .map(
                  (e) => PollResultQuestionModel.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : <PollResultQuestionModel>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      'description': description,
      'status': status,
      'startDate': startDate,
      'endDate': endDate,
      'hasParticipated': hasParticipated,
      'canViewResults': canViewResults,
      'questions': questions.map((e) => e.toJson()).toList(),
      'results': results.map((e) => e.toJson()).toList(),
      if (phase != null) 'phase': phase,
      if (serverTime != null) 'serverTime': serverTime,
    };
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '0') ?? 0;
  }
}

class PollQuestionModel {
  final String? id;
  final String questionText;
  final int order;
  final List<PollOptionModel> options;

  const PollQuestionModel({
    this.id,
    required this.questionText,
    required this.order,
    required this.options,
  });

  PollQuestionModel copyWith({
    String? id,
    String? questionText,
    int? order,
    List<PollOptionModel>? options,
  }) {
    return PollQuestionModel(
      id: id ?? this.id,
      questionText: questionText ?? this.questionText,
      order: order ?? this.order,
      options: options ?? this.options,
    );
  }

  factory PollQuestionModel.fromJson(Map<String, dynamic> json) {
    return PollQuestionModel(
      id: json['_id']?.toString(),
      questionText: (json['questionText'] ?? '').toString(),
      order: _toInt(json['order']),
      options: json['options'] is List
          ? (json['options'] as List)
                .map(
                  (e) => PollOptionModel.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <PollOptionModel>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'questionText': questionText,
      'order': order,
      'options': options.map((e) => e.toJson()).toList(),
    };
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '0') ?? 0;
  }
}

class PollOptionModel {
  final String? id;
  final String label;
  final int order;

  const PollOptionModel({this.id, required this.label, required this.order});

  PollOptionModel copyWith({String? id, String? label, int? order}) {
    return PollOptionModel(
      id: id ?? this.id,
      label: label ?? this.label,
      order: order ?? this.order,
    );
  }

  factory PollOptionModel.fromJson(Map<String, dynamic> json) {
    return PollOptionModel(
      id: json['_id']?.toString(),
      label: (json['label'] ?? '').toString(),
      order: _toInt(json['order']),
    );
  }

  Map<String, dynamic> toJson() {
    return {'_id': id, 'label': label, 'order': order};
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '0') ?? 0;
  }
}

class PollResultQuestionModel {
  final String? questionId;
  final String questionText;
  final int totalVotes;
  final List<PollResultOptionModel> options;

  const PollResultQuestionModel({
    this.questionId,
    required this.questionText,
    required this.totalVotes,
    required this.options,
  });

  factory PollResultQuestionModel.fromJson(Map<String, dynamic> json) {
    return PollResultQuestionModel(
      questionId: json['questionId']?.toString(),
      questionText: (json['questionText'] ?? '').toString(),
      totalVotes: _toInt(json['totalVotes']),
      options: json['options'] is List
          ? (json['options'] as List)
                .map(
                  (e) => PollResultOptionModel.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : <PollResultOptionModel>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'questionId': questionId,
      'questionText': questionText,
      'totalVotes': totalVotes,
      'options': options.map((e) => e.toJson()).toList(),
    };
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '0') ?? 0;
  }
}

class PollResultOptionModel {
  final String? optionId;
  final String label;
  final int votes;
  final double percentage;

  const PollResultOptionModel({
    this.optionId,
    required this.label,
    required this.votes,
    required this.percentage,
  });

  factory PollResultOptionModel.fromJson(Map<String, dynamic> json) {
    return PollResultOptionModel(
      optionId: json['optionId']?.toString(),
      label: (json['label'] ?? '').toString(),
      votes: _toInt(json['votes']),
      percentage: _toDouble(json['percentage']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'optionId': optionId,
      'label': label,
      'votes': votes,
      'percentage': percentage,
    };
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '0') ?? 0;
  }

  static double _toDouble(dynamic value) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return double.tryParse(value?.toString() ?? '0') ?? 0;
  }
}
