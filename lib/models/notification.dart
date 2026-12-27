// voter_model.dart

/// Pagination meta: { page, limit, total, pages }
class NotificationMeta {
  final int page;
  final int limit;
  final int total;
  final int pages;

  NotificationMeta({
    required this.page,
    required this.limit,
    required this.total,
    required this.pages,
  });

  factory NotificationMeta.fromJson(Map<String, dynamic> json) {
    return NotificationMeta(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? 0,
      pages: (json['pages'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'page': page,
    'limit': limit,
    'total': total,
    'pages': pages,
  };
}

class NotificationResponse {
  final List<NotificationModel> data;
  final NotificationMeta meta;

  NotificationResponse({required this.data, NotificationMeta? meta})
    : meta = meta ?? NotificationMeta(page: 1, limit: 20, total: 0, pages: 1);

  factory NotificationResponse.fromJson(Map<String, dynamic> json) {
    return NotificationResponse(
      data: ((json['data'] as List?) ?? const [])
          .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      meta: json['meta'] != null && json['meta'] is Map<String, dynamic>
          ? NotificationMeta.fromJson(json['meta'] as Map<String, dynamic>)
          : null,
    );
  }
}

class NotificationModel {
  final String id;
  final String img;
  final String title;
  final String desc;
  final String voterId;
  final String url;
  final String urlLable;
  final String urlType;
  final String status;
  final DateTime createdAt;

  /// Server copies by language code (`ar`, `en`); empty for untranslated notices.
  final Map<String, dynamic> translations;

  NotificationModel({
    required this.id,
    required this.img,
    required this.title,
    required this.desc,
    required this.voterId,
    required this.url,
    required this.urlLable,
    required this.urlType,
    required this.status,
    required this.createdAt,
    this.translations = const {},
  });

  String titleFor(String? languageCode) =>
      _translated(languageCode, 'title', title);

  String descFor(String? languageCode) =>
      _translated(languageCode, 'body', desc);

  String _translated(String? languageCode, String key, String fallback) {
    final copy = translations[languageCode];
    final value = copy is Map ? (copy[key] ?? '').toString() : '';
    return value.isEmpty ? fallback : value;
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: (json['_id'] ?? '').toString(),
      img: (json['img'] ?? '').toString().trim(),
      title: (json['title'] ?? '').toString(),
      desc: (json['desc'] ?? '').toString(),
      voterId: (json['voterId'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      urlLable: (json['urlLable'] ?? '').toString(),
      urlType: (json['urlType'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      createdAt: DateTime.parse(json['createdAt'] ?? ''),
      translations: json['translations'] is Map
          ? Map<String, dynamic>.from(json['translations'] as Map)
          : const {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'img': img,
      'title': title,
      'desc': desc,
      'voterId': voterId,
      'url': url,
      'urlLable': urlLable,
      'urlType': urlType,
      'status': status,
      'createdAt': createdAt,
      'translations': translations,
    };
  }

  @override
  String toString() {
    return 'NotificationModel(id: $id, img: $img, title: $title, desc: $desc, voterId: $voterId, url: $url, urlLable: $urlLable, urlType: $urlType, status: $status, createdAt: $createdAt)';
  }

  NotificationModel copyWith({
    String? id,
    String? img,
    String? title,
    String? desc,
    String? voterId,
    String? url,
    String? urlLable,
    String? urlType,
    String? status,
    DateTime? createdAt,
    Map<String, dynamic>? translations,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      img: img ?? this.img,
      title: title ?? this.title,
      desc: desc ?? this.desc,
      voterId: voterId ?? this.voterId,
      url: url ?? this.url,
      urlLable: urlLable ?? this.urlLable,
      urlType: urlType ?? this.urlType,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      translations: translations ?? this.translations,
    );
  }
}
