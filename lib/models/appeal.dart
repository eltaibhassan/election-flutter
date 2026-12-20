class AppealModel {
  final String? id;
  final String type;
  final String? filedAgainst;
  final String summary;
  final List<String> attachments;

  AppealModel({
    this.id,
    required this.type,
    required this.filedAgainst,
    required this.summary,
    required this.attachments,
  });

  factory AppealModel.fromJson(Map<String, dynamic> json) {
    return AppealModel(
      id: (json['_id'] ?? '').toString(),
      type: json['type'],
      filedAgainst: json['filedAgainst'],
      summary: json['summary'],
      attachments: json['attachments'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'type': type,
      'filedAgainst': filedAgainst,
      'summary': summary,
      'attachments': attachments,
    };
  }

  @override
  String toString() {
    return 'AppealModel(id: $id, type: $type, filedAgainst: $filedAgainst, summary: $summary, attachments: $attachments)';
  }

  AppealModel copyWith({
    String? id,
    String? type,
    String? filedAgainst,
    String? summary,
    List<String>? attachments,
  }) {
    return AppealModel(
      id: id ?? this.id,
      type: type ?? this.type,
      filedAgainst: filedAgainst ?? this.filedAgainst,
      summary: summary ?? this.summary,
      attachments: attachments ?? this.attachments,
    );
  }
}
