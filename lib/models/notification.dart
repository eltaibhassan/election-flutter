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
  final bool isSeen;
  final String status;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.img,
    required this.title,
    required this.desc,
    required this.voterId,
    required this.url,
    required this.urlLable,
    required this.urlType,
    required this.isSeen,
    required this.status,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: (json['_id'] ?? '').toString(),
      img: (json['img'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      desc: (json['desc'] ?? '').toString(),
      voterId: (json['voterId'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      urlLable: (json['urlLable'] ?? '').toString(),
      urlType: (json['urlType'] ?? '').toString(),
      isSeen: (json['isSeen'] ?? false) as bool,
      status: (json['status'] ?? '').toString(),
      createdAt: DateTime.parse(json['createdAt'] ?? ''),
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
      'isSeen': isSeen,
      'status': status,
      'createdAt': createdAt,
    };
  }

  @override
  String toString() {
    return 'NotificationModel(id: $id, img: $img, title: $title, desc: $desc, voterId: $voterId, url: $url, urlLable: $urlLable, urlType: $urlType, isSeen: $isSeen, status: $status, createdAt: $createdAt)';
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
    bool? isSeen,
    String? status,
    DateTime? createdAt,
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
      isSeen: isSeen ?? this.isSeen,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
