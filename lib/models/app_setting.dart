class AppSettingResponse {
  final AppSettingModel data;

  AppSettingResponse({required this.data});

  factory AppSettingResponse.fromJson(Map<String, dynamic> json) {
    return AppSettingResponse(
      data: AppSettingModel.fromJson(json['data'] as Map<String, dynamic>),
    );
  }
}

class AppSettingModel {
  final String id;
  final String logo;
  final String name;
  final String phone;
  final String whatsapp;
  final String website;
  final String facebook;
  final String twitter;
  final String email;
  final bool enableAdvertising;
  final String aboutApp;
  final String privacyPolicy;
  final String termsAndConditions;
  final String appStore;
  final String googlePlay;

  AppSettingModel({
    required this.id,
    required this.aboutApp,
    required this.logo,
    required this.name,
    required this.phone,
    required this.whatsapp,
    required this.website,
    required this.facebook,
    required this.twitter,
    required this.email,
    required this.enableAdvertising,
    required this.privacyPolicy,
    required this.termsAndConditions,
    required this.appStore,
    required this.googlePlay,
  });

  factory AppSettingModel.fromJson(Map<String, dynamic> json) {
    return AppSettingModel(
      id: (json['_id'] ?? '').toString(),
      aboutApp: (json['aboutApp'] ?? '').toString(),
      logo: (json['logo'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      whatsapp: (json['whatsapp'] ?? '').toString(),
      website: (json['website'] ?? '').toString(),
      facebook: (json['facebook'] ?? '').toString(),
      twitter: (json['twitter'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      enableAdvertising: (json['enableAdvertising'] ?? false) as bool,
      privacyPolicy: (json['privacyPolicy'] ?? '').toString(),
      termsAndConditions: (json['termsAndConditions'] ?? '').toString(),
      appStore: (json['appStore'] ?? '').toString(),
      googlePlay: (json['googlePlay'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'aboutApp': aboutApp,
      'logo': logo,
      'name': name,
      'phone': phone,
      'whatsapp': whatsapp,
      'website': website,
      'facebook': facebook,
      'twitter': twitter,
      'email': email,
      'enableAdvertising': enableAdvertising,
      'privacyPolicy': privacyPolicy,
      'termsAndConditions': termsAndConditions,
      'appStore': appStore,
      'googlePlay': googlePlay,
    };
  }

  @override
  String toString() {
    return 'GenSettingModel(id: $id, name: $name, phone: $phone, enableAdvertising: $enableAdvertising, aboutApp: $aboutApp, logo: $logo, privacyPolicy: $privacyPolicy, termsAndConditions: $termsAndConditions, appStore: $appStore, googlePlay: $googlePlay, facebook: $facebook, twitter: $twitter, email: $email, website: $website, whatsapp: $whatsapp)';
  }
}
