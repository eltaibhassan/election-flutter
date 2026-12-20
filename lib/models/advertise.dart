class AdvertiseResponse {
  final List<AdvertiseModel> data;

  AdvertiseResponse({required this.data});

  factory AdvertiseResponse.fromJson(Map<String, dynamic> json) {
    return AdvertiseResponse(
      data: (json['data'] as List)
          .map((item) => AdvertiseModel.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AdvertiseModel {
  final String id;
  final String title;
  final String desc;
  final String link;
  final String img;
  final String comName;
  final int startDate;
  final int endDate;
  final String mobile;
  final String whatsapp;
  final String facebook;
  final String twitter;
  final String latitude;
  final String longitude;
  final int createdAt;

  AdvertiseModel({
    required this.id,
    required this.img,
    required this.title,
    required this.desc,
    required this.link,
    required this.startDate,
    required this.endDate,
    required this.comName,
    required this.mobile,
    required this.whatsapp,
    required this.facebook,
    required this.twitter,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
  });

  @override
  String toString() {
    return 'StudentModel(img: $img, title: $title, link: $link, startDate: $startDate, latitude: $latitude, longitude: $longitude)';
  }

  factory AdvertiseModel.fromJson(Map<String, dynamic> json) {
    return AdvertiseModel(
      id: (json['_id'] ?? '').toString(),
      img: (json['img'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      desc: (json['desc'] ?? '').toString(),
      link: (json['link'] ?? '').toString(),
      startDate: num.tryParse('${json['startDate'] ?? 0}')?.toInt() ?? 0,
      endDate: num.tryParse('${json['endDate'] ?? 0}')?.toInt() ?? 0,
      comName: (json['comName'] ?? '').toString(),
      mobile: (json['phone'] ?? json['mobile'] ?? '').toString(),
      whatsapp: (json['whatsapp'] ?? '').toString(),
      facebook: (json['facebook'] ?? '').toString(),
      twitter: (json['twitter'] ?? '').toString(),
      latitude: (json['latitude'] ?? '').toString(),
      longitude: (json['longitude'] ?? '').toString(),
      createdAt:
          DateTime.tryParse('${json['createdAt'] ?? ''}')
              ?.millisecondsSinceEpoch ??
          0,
    );
  }
}
