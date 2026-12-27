import 'package:election/models/notification.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json([Map<String, dynamic>? translations]) => {
  '_id': '1',
  'title': 'ترشيح',
  'desc': 'قام الناخب أحمد بترشيحك.',
  'createdAt': '2026-12-26T10:00:00.000Z',
  'translations': ?translations,
};

void main() {
  test('shows the copy of the app language', () {
    final item = NotificationModel.fromJson(
      _json({
        'ar': {'title': 'ترشيح', 'body': 'قام الناخب أحمد بترشيحك.'},
        'en': {'title': 'Nomination', 'body': 'Ahmed has nominated you.'},
      }),
    );
    expect(item.titleFor('en'), 'Nomination');
    expect(item.descFor('en'), 'Ahmed has nominated you.');
    expect(item.titleFor('ar'), 'ترشيح');
    expect(item.descFor('ar'), 'قام الناخب أحمد بترشيحك.');
  });

  test('keeps title and desc for untranslated notices', () {
    final item = NotificationModel.fromJson(_json());
    expect(item.titleFor('en'), 'ترشيح');
    expect(item.descFor(null), 'قام الناخب أحمد بترشيحك.');
  });

  test('reads the optional img field and treats missing values as empty', () {
    expect(
      NotificationModel.fromJson({
        ..._json(),
        'img': ' /api/storage/notifications/a.webp ',
      }).img,
      '/api/storage/notifications/a.webp',
    );
    expect(NotificationModel.fromJson(_json()).img, '');
    expect(NotificationModel.fromJson({..._json(), 'img': null}).img, '');
    expect(NotificationModel.fromJson({..._json(), 'img': ''}).img, '');
  });
}
